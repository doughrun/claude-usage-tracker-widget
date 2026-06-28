import AppKit
import SwiftUI
import UsageCore
import WidgetKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private let model = AppModel()
    private var menuBarController: MenuBarController?
    private var poller: PollerService?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Best-effort. If the App Group container isn't available (signing not
        // set up yet), we still bring up the menu bar with a clear error.
        let storage: SharedStorage?
        do {
            storage = try SharedStorage()
        } catch {
            storage = nil
            model.snapshot = UsageSnapshot(
                state: .subprocessFailure,
                plan: nil,
                session: nil,
                weekly: nil,
                fetchedAt: Date()
            )
        }

        // Hydrate from the cache so we don't show empty bars for the first 12s.
        if let cached = storage?.read() {
            model.snapshot = cached
        }

        let menuBar = MenuBarController(model: model) { [weak self] in
            self?.poller?.pollNow()
        }
        self.menuBarController = menuBar

        let poller = PollerService(
            interval: 5 * 60,
            fetcher: UsageFetcher(debugStorage: storage),
            storage: storage,
            onUpdate: { [weak self] snapshot in
                self?.model.snapshot = snapshot
                WidgetCenter.shared.reloadAllTimelines()
            }
        )
        self.poller = poller
        poller.start()
    }
}
