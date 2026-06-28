# Claude Usage Tracker Widget

Native macOS menu-bar app + Notification Center widget showing Claude Pro/Max
session and weekly usage. See `README.md` for the user-facing overview and the
"How it works" internals.

## Installing on a new Mac (runbook for Claude)

When the user says "install this," follow these steps in order. This builds from
source and signs with **the user's own Apple ID** — there is no prebuilt binary,
because the App Group + widget entitlements must be re-signed per machine.

**1. Check prerequisites.** Report any that are missing before continuing:
   - macOS 14+ (`sw_vers -productVersion`).
   - Xcode installed and its command-line tools selected
     (`xcodebuild -version` must succeed — not just the bare CLI tools).
   - An Apple ID signed into Xcode (Settings → Accounts). A **free Personal
     Team is enough.** This cannot be automated — if signing later fails with
     "requires a development team", tell the user to open Xcode once, sign in,
     then re-run. Verify a signing identity exists:
     `security find-identity -v -p codesigning | grep "Apple Development"`.
   - `claude` (Claude Code) on PATH and signed into a Pro/Max plan — the app
     reads usage from `claude /usage`. If absent: https://claude.ai/download.
   - `xcodegen`: if `command -v xcodegen` fails, **prompt** the user to install
     it (`brew install xcodegen`) — it's a system tool, don't auto-install.

**2. Build and install.** Run from the repo root:
   ```bash
   ./scripts/rebuild-and-install.sh
   ```
   This regenerates the Xcode project, builds Release with
   `-allowProvisioningUpdates`, installs `ClaudeUsageHelper.app` to
   `/Applications`, and launches it. The menu-bar icon appears within ~12s.
   - If the Apple ID has **more than one team**, the build may be ambiguous —
     re-run with `DEVELOPMENT_TEAM=<TEAMID> ./scripts/rebuild-and-install.sh`
     (find IDs via `security find-identity -v -p codesigning`).
   - If it fails with **"Failed to register bundle identifier"** (the
     `com.doranyakovi.*` IDs are already tied to this Apple ID under another
     team), change the prefix — see "Changing the bundle-ID prefix" below.

**3. Set up auto-rebuild (recommended).** Free Personal Team provisioning
   profiles expire every 7 days, which would silently break the app. Install
   the launchd agent that rebuilds every 6 days:
   ```bash
   ./scripts/install-launchd.sh
   ```
   It deploys a per-user copy of the rebuild script + launchd plist (paths are
   substituted for this machine). Skip only if the user has a paid developer
   account or doesn't mind manual weekly rebuilds.

**4. Add the widget.** Tell the user (Claude can't do this — it's a GUI action):
   right-click the desktop or open Notification Center → **Edit Widgets** →
   search "Claude Usage" → drag out the medium widget.

### Changing the bundle-ID prefix

Only needed if step 2 hits "Failed to register bundle identifier." Replace
`com.doranyakovi.claudeusage` with the user's own reverse-DNS prefix in **all**
of these — the App Group string must stay identical across the entitlements and
`AppGroup.swift`, or the helper and widget won't share data:
- `project.yml` — `bundleIdPrefix` and both `PRODUCT_BUNDLE_IDENTIFIER` lines
- `Sources/UsageCore/Storage/AppGroup.swift` — `identifier`
- `ClaudeUsageHelper/Resources/ClaudeUsageHelper.entitlements` — app group
- `ClaudeUsageWidget/Resources/ClaudeUsageWidget.entitlements` — app group

Then re-run `./scripts/rebuild-and-install.sh`.

## Stack (pinned)

- Swift 5.9, macOS deployment target 14.0
- XcodeGen (project generated from `project.yml`; `.xcodeproj` is gitignored)
- WidgetKit + SwiftUI; no third-party packages
- Mac-only. Builds require Xcode + an Apple ID for App Group entitlements.

## Where things live

- `Sources/UsageCore/` — shared library (models, ANSI/regex parsing, PTY
  subprocess, App Group storage, SwiftUI views). Built by both targets.
- `ClaudeUsageHelper/` — menu-bar app (LSUIElement). Polls every 5 min.
- `ClaudeUsageWidget/` — WidgetKit extension. Reads the cached snapshot only.
- `scripts/` — `rebuild-and-install.sh` (build + install to /Applications),
  `install-launchd.sh` (deploy the 6-day auto-rebuild agent), and the launchd
  plist template.
- `project.yml` — XcodeGen config; regenerate the project with `xcodegen generate`.

## Commands

```bash
xcodegen generate              # regenerate ClaudeUsageWidget.xcodeproj
swift test                     # run the 21 UsageCore unit tests
./scripts/rebuild-and-install.sh   # build Release + install to /Applications
./scripts/install-launchd.sh       # set up the 6-day auto-rebuilder
```

## Non-obvious gotchas

- **No API for plan usage.** Anthropic exposes session/weekly limits only via
  Claude Code's interactive `/usage` TUI, so the helper drives `claude` under a
  pseudo-TTY and regex-parses ANSI output. A future Claude Code release could
  change that layout and break `UsageOutputParser`.
- **Credentials are never touched.** The helper strips `ANTHROPIC_API_KEY` /
  `CLAUDE_CODE_OAUTH_TOKEN` from the spawned env so it always uses the normal
  Pro/Max OAuth, even when launched from inside a Claude Code session.
- **launchd can't run scripts from `~/Documents`** (macOS TCC blocks it), which
  is why `install-launchd.sh` copies the script to `~/Library/Application Support`.
- **Scripts must stay path-portable.** `rebuild-and-install.sh` resolves the
  project dir from its own location (source tree) or the plist's `PROJECT_DIR`
  env var (deployed copy) — never hardcode `/Users/...`.
