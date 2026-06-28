import Foundation
import UsageCore

/// Polls `/usage` at a fixed interval, runs the fetch off the main thread,
/// writes results to shared storage, and notifies the main actor.
final class PollerService {

    private let interval: TimeInterval
    private let fetcher: UsageFetcher
    private let storage: SharedStorage?
    private let onUpdate: @Sendable @MainActor (UsageSnapshot) -> Void

    private var timer: DispatchSourceTimer?
    private let pollQueue = DispatchQueue(label: "com.doranyakovi.claudeusage.poller", qos: .utility)
    private var inFlight = false
    private let inFlightLock = NSLock()

    init(
        interval: TimeInterval,
        fetcher: UsageFetcher,
        storage: SharedStorage?,
        onUpdate: @escaping @Sendable @MainActor (UsageSnapshot) -> Void
    ) {
        self.interval = interval
        self.fetcher = fetcher
        self.storage = storage
        self.onUpdate = onUpdate
    }

    func start() {
        // Schedule the timer. First poll fires immediately so the menu bar
        // reflects real state within ~12 s of launch.
        let timer = DispatchSource.makeTimerSource(queue: pollQueue)
        timer.schedule(deadline: .now() + 0.5, repeating: interval, leeway: .seconds(2))
        timer.setEventHandler { [weak self] in self?.poll() }
        timer.resume()
        self.timer = timer
    }

    func pollNow() {
        pollQueue.async { [weak self] in self?.poll() }
    }

    private func poll() {
        // De-duplicate overlapping calls (manual refresh + scheduled refresh).
        inFlightLock.lock()
        if inFlight {
            inFlightLock.unlock()
            return
        }
        inFlight = true
        inFlightLock.unlock()

        defer {
            inFlightLock.lock()
            inFlight = false
            inFlightLock.unlock()
        }

        let snapshot = fetcher.fetch()
        // Best-effort persist. If storage isn't available we still update the UI.
        if let storage {
            try? storage.write(snapshot)
        }
        let update = onUpdate
        Task { @MainActor in update(snapshot) }
    }
}
