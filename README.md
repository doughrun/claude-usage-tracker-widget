# Claude Usage Tracker Widget

A native macOS menu-bar app and Notification Center widget that shows your Claude Pro/Max **session** and **weekly** usage at a glance, styled like the macOS Batteries widget. Refreshes every 5 minutes, color-coded by threshold, adapts to dark/light mode.

> **Requires Claude Code installed and signed into a Pro/Max plan.** This app does not handle credentials — it asks Claude Code for your usage data and never sees your tokens.

## What you get

- **`ClaudeUsageHelper.app`** — invisible menu bar app. Polls `claude /usage` every 5 minutes via a hidden background process. Click the menu bar icon to open a popover with the current bars + manual refresh.
- **`ClaudeUsageWidget.appex`** — WidgetKit medium-size widget for Notification Center / Desktop. Reads the helper's cached snapshot (no network, no subprocess in the widget itself).

Both share data through an App Group container at `~/Library/Group Containers/group.com.doranyakovi.claudeusage/snapshot.json`.

## How it works

The widget UI you see is built on top of one fact: **Anthropic publishes no API for Claude.ai plan usage**. The 5-hour session window and weekly limits are Pro/Max constructs, only exposed through Claude Code's interactive `/usage` slash command.

So the helper:

1. Spawns `claude` under a **pseudo-TTY** (because `/usage` is a TUI command, not scriptable from `-p` mode).
2. Sends `/usage\r`, waits ~4 seconds for the TUI to render, sends `/exit\r`.
3. Captures the ANSI output, strips escape codes, regex-parses the percentages and reset times.
4. Writes a `UsageSnapshot` JSON to the App Group container.
5. Calls `WidgetCenter.shared.reloadAllTimelines()` so the widget redraws.

The helper explicitly **strips Claude Code's environment variables** (`ANTHROPIC_API_KEY`, `CLAUDE_CODE_OAUTH_TOKEN`, etc.) before spawning, so it always uses your normal Pro/Max OAuth — even when launched from inside a Claude Code session.

## Requirements

- macOS 14 (Sonoma) or later
- Xcode 15 or later
- An Apple ID signed into Xcode (free Personal Team is fine — needed for App Group entitlements)
- [Claude Code](https://claude.ai/download) installed and signed into a Pro/Max account

## Quick install

If you have [Claude Code](https://claude.ai/download), just open this folder and
tell it **"install this widget"** — it follows the runbook in `CLAUDE.md`
(prerequisite checks, build, install, auto-rebuild setup).

To do it yourself in one command (needs Xcode, an Apple ID signed into Xcode, and
`xcodegen` via `brew install xcodegen`):

```bash
./scripts/rebuild-and-install.sh      # build + install to /Applications
./scripts/install-launchd.sh          # optional: auto-rebuild every 6 days
```

Then add the widget: right-click the desktop → **Edit Widgets** → search
"Claude Usage" → drag out the medium widget.

## Build & run (in Xcode)

```bash
# 1. Generate the .xcodeproj from project.yml
xcodegen generate

# 2. Open in Xcode
open ClaudeUsageWidget.xcodeproj
```

In Xcode:

1. Select the `ClaudeUsageHelper` scheme (top toolbar).
2. **Signing & Capabilities** tab on each target (helper + widget):
   - Pick your Apple ID team in "Team".
   - If you see "Failed to register bundle identifier", change `PRODUCT_BUNDLE_IDENTIFIER` to use your own prefix (e.g. `com.yourname.claudeusage.helper` and `…helper.widget`). Update `Sources/UsageCore/Storage/AppGroup.swift` to match.
3. Hit ⌘R to build & run.

The menu bar icon (a chart icon, tinted by your highest usage) should appear within ~12 seconds. Click it to see the popover.

To install the widget:

1. Right-click your desktop or Notification Center → **Edit Widgets**
2. Search "Claude Usage" → drag the medium widget out

## First-run states

| State | What you see | What to do |
|---|---|---|
| Claude Code not on PATH | ⚠ icon, "Setup needed" popover | Install Claude Code from claude.ai/download |
| Claude Code not signed in | ⚠ icon, "Sign in to Claude Code" | Open Terminal, run `claude`, complete login |
| Account is API, not Pro/Max | ⚠ icon, "Pro/Max subscription required" | Switch to a Pro/Max plan or skip this widget |
| All good | Colored chart icon, two bars | Nothing — refreshes every 5 min |

## Run tests

```bash
swift test
```

21 unit tests covering the parser, reset-time formatter, threshold colors, and ANSI stripping.

## Project layout

```
.
├── Package.swift                      # SPM manifest for UsageCore
├── project.yml                        # XcodeGen config (regenerates .xcodeproj)
├── Sources/UsageCore/
│   ├── Models/                        # UsageSnapshot, UsageBar, UsageError
│   ├── Parsing/                       # ANSI strip, regex parsers, ResetTimeParser
│   ├── Subprocess/                    # PTY wrapper, UsageFetcher orchestrator
│   ├── Storage/                       # App Group JSON I/O
│   └── UI/                            # SwiftUI views shared by helper & widget
├── Tests/UsageCoreTests/              # XCTest target
├── ClaudeUsageHelper/                 # Menu bar app (App target)
└── ClaudeUsageWidget/                 # WidgetKit extension (app-extension target)
```

## Why a helper + widget instead of just a widget?

WidgetKit doesn't honor frequent refresh requests — Apple budgets ~40-70 background refreshes/day, so even if you ask for 1-min, you get ~15-30 min in practice. The helper polls reliably every 5 min and pushes timeline reloads to the widget, so the cached snapshot stays fresh regardless of what the OS decides.

## Color thresholds

| % | Color (light/dark adapts via SwiftUI semantics) |
|---|---|
| 0–49% | Green |
| 50–74% | Yellow |
| 75–99% | Red |
| 100% | Primary (black in light, white in dark) |

Set in `Sources/UsageCore/UI/ThresholdColor.swift` if you want to tune them.
