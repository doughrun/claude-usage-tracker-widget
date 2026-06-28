import Foundation

/// Orchestrates the full poll cycle:
///   1. Locate the `claude` binary on the user's PATH
///   2. Spawn it under a PTY with Claude-Code-internal env vars stripped
///   3. Drive `/usage` and `/exit` via the PTY
///   4. Parse the captured output into a `UsageSnapshot`
public struct UsageFetcher {

    public struct Configuration {
        /// PTY lifetime per poll. We only need long enough for the welcome
        /// banner + status bar to render. Generous margin to cover cold-start
        /// jitter, otherwise we sometimes kill claude before the status bar
        /// row appears and the parser sees nothing → "Setup needed".
        public var totalRuntime: TimeInterval = 10.0
        /// When to send `/exit\r` so claude shuts down cleanly.
        public var sendExitAfter: TimeInterval = 6.0
        /// Locations to search for the `claude` binary.
        public var fallbackPaths: [String] = [
            "\(NSHomeDirectory())/.local/bin/claude",
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude",
            "/usr/bin/claude",
        ]

        public init() {}
    }

    public let configuration: Configuration
    public let debugStorage: SharedStorage?

    public init(configuration: Configuration = Configuration(), debugStorage: SharedStorage? = nil) {
        self.configuration = configuration
        self.debugStorage = debugStorage
    }

    public func fetch(now: Date = Date()) -> UsageSnapshot {
        guard let claudePath = locateClaude() else {
            let searched = configuration.fallbackPaths.joined(separator: ", ")
            writeDebugLog(header: "cliMissing", body: "Searched: \(searched)", now: now)
            return UsageSnapshot(
                state: .cliMissing,
                plan: nil,
                session: nil,
                weekly: nil,
                fetchedAt: now
            )
        }

        let env = sanitizedEnv()
        // We do NOT send `/usage` — the status bar at the top of the welcome
        // screen contains everything we need (Session %, Reset duration,
        // Weekly %, Weekly Reset duration). Calling /usage would hit
        // Anthropic's rate-limited usage endpoint unnecessarily.
        let plan = PTYProcess.Plan(
            command: claudePath,
            args: [],
            env: env,
            inputs: [
                (configuration.sendExitAfter, "/exit\r"),
            ],
            totalRuntime: configuration.totalRuntime
        )

        let result: PTYProcess.Result
        do {
            result = try PTYProcess.run(plan)
        } catch PTYProcess.Failure.commandNotFound {
            writeDebugLog(header: "cliMissing (commandNotFound from PTY)", body: claudePath, now: now)
            return UsageSnapshot(state: .cliMissing, plan: nil, session: nil, weekly: nil, fetchedAt: now)
        } catch {
            writeDebugLog(header: "subprocessFailure", body: "\(error)", now: now)
            return UsageSnapshot(
                state: .subprocessFailure,
                plan: nil,
                session: nil,
                weekly: nil,
                fetchedAt: now
            )
        }

        // Auth missing: the welcome banner shows a login prompt instead of session info.
        let cleaned = ANSI.strip(result.output)
        if cleaned.range(of: "Welcome to Claude Code", options: .caseInsensitive) != nil
            && cleaned.range(of: "log in", options: .caseInsensitive) != nil {
            return UsageSnapshot(state: .notAuthenticated, plan: nil, session: nil, weekly: nil, fetchedAt: now)
        }
        if cleaned.range(of: "auth login", options: .caseInsensitive) != nil
            && cleaned.range(of: "Current session", options: .caseInsensitive) == nil {
            return UsageSnapshot(state: .notAuthenticated, plan: nil, session: nil, weekly: nil, fetchedAt: now)
        }

        do {
            let parsed = try UsageOutputParser.parse(result.output, now: now)
            let planLabel = parsed.plan ?? "nil"
            let sessionPct = parsed.session?.percent ?? -1
            let weeklyPct = parsed.weekly?.percent ?? -1
            writeDebugLog(
                header: "ok — session=\(sessionPct) weekly=\(weeklyPct) plan=\(planLabel)",
                body: result.output,
                now: now
            )
            return UsageSnapshot(
                state: .ok,
                plan: parsed.plan,
                session: parsed.session,
                weekly: parsed.weekly,
                fetchedAt: now
            )
        } catch UsageError.notSubscriptionPlan {
            writeDebugLog(header: "notSubscriptionPlan", body: result.output, now: now)
            return UsageSnapshot(state: .notSubscriptionPlan, plan: nil, session: nil, weekly: nil, fetchedAt: now)
        } catch {
            writeDebugLog(header: "parseFailure: \(error)", body: result.output, now: now)
            return UsageSnapshot(state: .parseFailure, plan: nil, session: nil, weekly: nil, fetchedAt: now)
        }
    }

    private func writeDebugLog(header: String, body: String, now: Date) {
        guard let debugStorage else { return }
        let stripped = ANSI.strip(body)
        let formatted = """
        --- Claude Usage Helper debug log ---
        Captured at: \(ISO8601DateFormatter().string(from: now))
        Result: \(header)

        --- Raw output (\(body.count) chars) ---
        \(body)

        --- ANSI-stripped (\(stripped.count) chars) ---
        \(stripped)
        """
        debugStorage.writeDebugLog(formatted)
    }

    private func locateClaude() -> String? {
        for candidate in configuration.fallbackPaths {
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    /// Builds an env that mimics a clean login shell — explicitly drops every
    /// Claude-Code-injected variable that would force the child to authenticate
    /// against the API account instead of the user's normal subscription OAuth.
    private func sanitizedEnv() -> [String: String] {
        let stripped: Set<String> = [
            "ANTHROPIC_API_KEY",
            "ANTHROPIC_AUTH_TOKEN",
            "ANTHROPIC_BASE_URL",
            "CLAUDE_CODE_OAUTH_TOKEN",
            "CLAUDE_CODE_PROVIDER_MANAGED_BY_HOST",
            "CLAUDE_CODE_ENTRYPOINT",
            "CLAUDE_CODE_EXECPATH",
            "CLAUDE_AGENT_SDK_VERSION",
            "CLAUDE_INTERNAL_FC_OVERRIDES",
            "CLAUDECODE",
        ]
        var env: [String: String] = [
            "HOME": NSHomeDirectory(),
            "USER": NSUserName(),
            "SHELL": "/bin/zsh",
            "TERM": "xterm-256color",
            "LANG": ProcessInfo.processInfo.environment["LANG"] ?? "en_US.UTF-8",
            "PATH": [
                "\(NSHomeDirectory())/.local/bin",
                "/opt/homebrew/bin",
                "/usr/local/bin",
                "/usr/bin",
                "/bin",
                "/usr/sbin",
                "/sbin",
            ].joined(separator: ":"),
        ]
        for (key, value) in ProcessInfo.processInfo.environment where !stripped.contains(key) {
            // Only add keys that don't conflict with our explicit ones above.
            if env[key] == nil {
                env[key] = value
            }
        }
        return env
    }
}
