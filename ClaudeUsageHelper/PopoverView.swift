import SwiftUI
import AppKit
import UsageCore

/// Content of the menu bar popover. Same `UsageView` the widget uses, plus
/// a footer with last-updated timestamp and a manual refresh button.
struct PopoverView: View {

    @ObservedObject var model: AppModel
    let onRefreshRequested: () -> Void

    var body: some View {
        // Inner spacing intentionally matches the widget — UsageView with
        // default (non-compact) spacing. Only the outer padding and the
        // gap to the footer are tightened to keep the popover short.
        VStack(alignment: .leading, spacing: 6) {
            UsageView(snapshot: model.snapshot)

            HStack(spacing: 6) {
                Text(footerText)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                if isErrorState {
                    Button("Reveal log") {
                        revealDebugLog()
                    }
                    .buttonStyle(.borderless)
                    .controlSize(.small)
                    .help("Open the last-output.txt debug file in Finder")
                }
                Button {
                    onRefreshRequested()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
                .help("Refresh now")

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.borderless)
                .controlSize(.small)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(width: 320, height: 175, alignment: .topLeading)
    }

    private var isErrorState: Bool {
        guard let state = model.snapshot?.state else { return true }
        return state != .ok
    }

    private func revealDebugLog() {
        guard let storage = try? SharedStorage() else { return }
        let url = storage.debugLogURL
        if !FileManager.default.fileExists(atPath: url.path) {
            storage.writeDebugLog("(no /usage output captured yet — wait for the next poll, then re-open this)")
        }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private var footerText: String {
        guard let snapshot = model.snapshot else { return "Polling…" }
        let elapsed = Date().timeIntervalSince(snapshot.fetchedAt)
        if elapsed < 60 { return "Just updated" }
        if elapsed < 3600 { return "Updated \(Int(elapsed / 60))m ago" }
        return "Updated \(Int(elapsed / 3600))h ago"
    }
}

