import SwiftUI
import UsageCore
import WidgetKit

struct ClaudeUsageWidgetEntryView: View {
    var entry: UsageEntry

    var body: some View {
        UsageView(snapshot: entry.snapshot, now: entry.date)
    }
}
