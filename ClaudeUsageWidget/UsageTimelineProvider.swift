import WidgetKit
import UsageCore

struct UsageEntry: TimelineEntry {
    let date: Date
    let snapshot: UsageSnapshot?
}

/// Reads the latest snapshot from the App Group container. We never make
/// network calls or spawn processes from the widget extension — the helper
/// app keeps the file fresh.
struct UsageTimelineProvider: TimelineProvider {

    func placeholder(in context: Context) -> UsageEntry {
        UsageEntry(date: Date(), snapshot: previewSnapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (UsageEntry) -> Void) {
        let snapshot: UsageSnapshot? = (try? SharedStorage())?.read() ?? previewSnapshot()
        completion(UsageEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UsageEntry>) -> Void) {
        let snapshot = (try? SharedStorage())?.read()
        let entry = UsageEntry(date: Date(), snapshot: snapshot)
        // Ask the OS to refresh in 5 minutes. The OS may delay this — that's fine,
        // because the helper keeps the file fresh and pushes reloadAllTimelines().
        let next = Date().addingTimeInterval(5 * 60)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func previewSnapshot() -> UsageSnapshot {
        UsageSnapshot(
            state: .ok,
            plan: "Claude Max",
            session: UsageBar(percent: 0.42, resetsAt: Date().addingTimeInterval(3 * 3600 + 14 * 60)),
            weekly: UsageBar(percent: 0.78, resetsAt: Date().addingTimeInterval(5 * 24 * 3600)),
            fetchedAt: Date()
        )
    }
}
