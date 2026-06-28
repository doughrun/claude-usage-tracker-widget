import SwiftUI

/// The shared body view used by both the widget and the helper popover.
/// Renders the header (title + plan) and two bars; falls back to a setup-needed
/// view when the snapshot is missing or in an error state.
public struct UsageView: View {

    let snapshot: UsageSnapshot?
    let now: Date
    let compact: Bool

    public init(snapshot: UsageSnapshot?, now: Date = Date(), compact: Bool = false) {
        self.snapshot = snapshot
        self.now = now
        self.compact = compact
    }

    public var body: some View {
        if let snapshot, snapshot.state == .ok {
            okBody(snapshot)
        } else {
            errorBody(snapshot)
        }
    }

    @ViewBuilder
    private func okBody(_ snapshot: UsageSnapshot) -> some View {
        VStack(alignment: .leading, spacing: compact ? 4 : 8) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: "bolt.circle.fill")
                    .font(.callout)
                    .foregroundStyle(.primary)
                Text("Claude Usage")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                if let plan = snapshot.plan {
                    Text(plan)
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            BarRow(symbolName: "clock.fill", title: "Session", bar: snapshot.session, now: now, compact: compact)
            BarRow(symbolName: "calendar", title: "Weekly", bar: snapshot.weekly, now: now, compact: compact)
        }
        .padding(.vertical, compact ? 0 : 2)
    }

    @ViewBuilder
    private func errorBody(_ snapshot: UsageSnapshot?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text("Setup needed")
                    .font(.callout.weight(.semibold))
            }
            Text(message(for: snapshot?.state))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func message(for state: UsageState?) -> String {
        switch state {
        case .none:
            return "Waiting for the first poll. Open the menu bar app to refresh."
        case .cliMissing:
            return "Claude Code is not installed. Install from claude.ai/download, then launch the helper app again."
        case .notAuthenticated:
            return "Sign in to Claude Code: open Terminal and run `claude`, then return here."
        case .notSubscriptionPlan:
            return "Your Claude Code account isn't on a Pro/Max subscription, so /usage isn't available."
        case .parseFailure, .subprocessFailure:
            return "Couldn't read /usage. The Claude Code TUI may have changed — check the helper logs."
        case .ok:
            return ""
        }
    }
}
