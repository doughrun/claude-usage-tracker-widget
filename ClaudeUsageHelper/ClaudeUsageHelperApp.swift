import SwiftUI

@main
struct ClaudeUsageHelperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // We have no windows — everything lives in the menu bar.
        // `Settings` keeps SwiftUI happy without showing anything.
        Settings {
            EmptyView()
        }
    }
}
