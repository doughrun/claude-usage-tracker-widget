import Foundation
import Darwin

/// Runs a command attached to a pseudo-terminal so that TUI programs (which
/// detect `isatty()` and refuse to render otherwise) work correctly.
///
/// Use `run(command:args:env:input:output:timeout:)` to:
///   1. fork+exec the child under a freshly allocated PTY (`forkpty`)
///   2. write `input` to the child's stdin (after `inputDelay`)
///   3. capture all stdout for `timeout` seconds
///   4. terminate the child and return whatever was captured
///
/// This is intentionally a screen-scraping pattern, not a request/response
/// protocol — the TUI we wrap (claude /usage) doesn't expose anything else.
enum PTYProcess {

    struct Plan {
        var command: String                     // absolute path or unqualified name
        var args: [String]
        var env: [String: String]               // full env (we do NOT inherit)
        var inputs: [(delay: TimeInterval, text: String)]
        var totalRuntime: TimeInterval
        var windowColumns: UInt16 = 200         // TUI needs room or it wraps
        var windowRows: UInt16 = 60
    }

    enum Failure: Error, Equatable {
        case forkptyFailed(Int32)
        case execFailed(Int32)
        case commandNotFound(String)
    }

    struct Result {
        let output: String
        let exitStatus: Int32?     // nil if we killed it on timeout
    }

    static func run(_ plan: Plan) throws -> Result {
        // Resolve absolute path for the command if needed.
        let absolutePath = try resolveCommand(plan.command, env: plan.env)

        // Set up the desired window size BEFORE forkpty so the child
        // inherits it. Without this, macOS gives the child a 0×0 PTY and
        // most TUIs refuse to render or wrap aggressively.
        var winsize = winsize(
            ws_row: plan.windowRows,
            ws_col: plan.windowColumns,
            ws_xpixel: 0,
            ws_ypixel: 0
        )

        // Allocate PTY + fork. Pass winsize so the slave is sized correctly
        // before exec.
        var amaster: Int32 = -1
        let pid = withUnsafeMutablePointer(to: &winsize) { wsPtr -> pid_t in
            forkpty(&amaster, nil, nil, wsPtr)
        }

        if pid < 0 {
            throw Failure.forkptyFailed(errno)
        }

        if pid == 0 {
            // Child process. Build C-string argv + envp, then execve.
            childExec(path: absolutePath, args: [absolutePath] + plan.args, env: plan.env)
            // childExec never returns on success; if we get here, exec failed.
            _exit(127)
        }

        // Parent. forkpty already applied our window size to the slave PTY.
        defer { close(amaster) }

        let outputAccumulator = OutputAccumulator()
        let readerQueue = DispatchQueue(label: "ptyprocess.reader")
        let stopFlag = StopFlag()

        // Reader.
        readerQueue.async {
            var buf = [UInt8](repeating: 0, count: 4096)
            while !stopFlag.isSet {
                let n = buf.withUnsafeMutableBufferPointer { ptr -> Int in
                    Darwin.read(amaster, ptr.baseAddress, ptr.count)
                }
                if n > 0 {
                    let chunk = Data(bytes: buf, count: n)
                    if let s = String(data: chunk, encoding: .utf8) {
                        outputAccumulator.append(s)
                    }
                } else if n == 0 {
                    break // EOF
                } else {
                    if errno == EINTR { continue }
                    break // EIO when child closes PTY etc.
                }
            }
        }

        // Writer: schedule each input after its delay.
        let writerQueue = DispatchQueue(label: "ptyprocess.writer")
        let startedAt = Date()
        for input in plan.inputs {
            writerQueue.asyncAfter(deadline: .now() + input.delay) {
                guard !stopFlag.isSet else { return }
                _ = input.text.withCString { cstr in
                    Darwin.write(amaster, cstr, strlen(cstr))
                }
            }
        }

        // Wait until total runtime elapses, then terminate.
        let elapsed = Date().timeIntervalSince(startedAt)
        let remaining = max(0, plan.totalRuntime - elapsed)
        Thread.sleep(forTimeInterval: remaining)

        stopFlag.set()
        // Try a polite exit first.
        kill(pid, SIGTERM)
        // Give the child a moment to flush, then force.
        usleep(100_000)
        var status: Int32 = 0
        let waitResult = waitpid(pid, &status, WNOHANG)
        if waitResult == 0 {
            kill(pid, SIGKILL)
            _ = waitpid(pid, &status, 0)
        }

        // Allow the reader queue to drain anything pending.
        readerQueue.sync { }

        let exitStatus: Int32? = WIFEXITED(status) ? WEXITSTATUS(status) : nil
        return Result(output: outputAccumulator.snapshot(), exitStatus: exitStatus)
    }

    // MARK: - Helpers

    private static func resolveCommand(_ command: String, env: [String: String]) throws -> String {
        if command.hasPrefix("/") {
            guard FileManager.default.isExecutableFile(atPath: command) else {
                throw Failure.commandNotFound(command)
            }
            return command
        }
        // Look up on the env's PATH.
        let path = env["PATH"] ?? ""
        for dir in path.split(separator: ":") {
            let candidate = "\(dir)/\(command)"
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        throw Failure.commandNotFound(command)
    }

    private static func childExec(path: String, args: [String], env: [String: String]) {
        // argv
        var argvBuffers: [UnsafeMutablePointer<CChar>?] = args.map { strdup($0) }
        argvBuffers.append(nil)

        // envp
        var envBuffers: [UnsafeMutablePointer<CChar>?] = env.map { strdup("\($0.key)=\($0.value)") }
        envBuffers.append(nil)

        argvBuffers.withUnsafeMutableBufferPointer { argvPtr in
            envBuffers.withUnsafeMutableBufferPointer { envPtr in
                _ = execve(path, argvPtr.baseAddress, envPtr.baseAddress)
            }
        }
        // Only reached on failure; let the caller _exit.
    }

    // Tiny helpers that aren't bridged into Swift.
    private static func WIFEXITED(_ status: Int32) -> Bool {
        (status & 0x7f) == 0
    }
    private static func WEXITSTATUS(_ status: Int32) -> Int32 {
        (status >> 8) & 0xff
    }
}

/// Thread-safe append-only string accumulator.
private final class OutputAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer = ""
    func append(_ s: String) { lock.lock(); buffer.append(s); lock.unlock() }
    func snapshot() -> String { lock.lock(); defer { lock.unlock() }; return buffer }
}

private final class StopFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    var isSet: Bool { lock.lock(); defer { lock.unlock() }; return value }
    func set() { lock.lock(); value = true; lock.unlock() }
}
