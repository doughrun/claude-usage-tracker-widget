import AppKit
import SwiftUI
import UsageCore
import Combine

/// Owns the `NSStatusItem` (menu bar icon) and the click-to-open `NSPopover`
/// that shows the current usage bars.
@MainActor
final class MenuBarController {

    private let model: AppModel
    private let onRefreshRequested: () -> Void
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var cancellable: AnyCancellable?

    init(model: AppModel, onRefreshRequested: @escaping () -> Void) {
        self.model = model
        self.onRefreshRequested = onRefreshRequested

        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        self.popover.behavior = .transient
        // Hard-code the popover to a tight size. NSPopover's auto-sizing of
        // SwiftUI content is unreliable here — it was inflating to several
        // hundred points and SwiftUI distributed the extra space as huge
        // gaps. With a fixed size the SwiftUI VStack lays out at its
        // intrinsic spacing without stretching.
        self.popover.contentSize = NSSize(width: 320, height: 175)

        configureStatusItemButton()
        rebuildPopoverContent()

        // Update menu bar icon tint whenever the snapshot changes.
        cancellable = model.$snapshot.sink { [weak self] snapshot in
            self?.applyMenuBarAppearance(for: snapshot)
            self?.rebuildPopoverContent()
        }
    }

    // MARK: - Status item

    /// Anthropic / Claude brand orange (warm peach). Used for the menu bar icon.
    private static let claudeOrange = NSColor(red: 217/255, green: 119/255, blue: 87/255, alpha: 1.0)

    /// SF Symbol used for the menu bar icon. `timer.circle.fill` reads as a
    /// clean clock face inside a soft circle — smoother than `stopwatch.fill`
    /// and multi-layer so the orange/white palette renders properly.
    private static let menuBarSymbolName = "timer.circle.fill"

    private func configureStatusItemButton() {
        guard let button = statusItem.button else { return }
        button.image = makeBrandedIcon(symbolName: Self.menuBarSymbolName)
        button.imagePosition = .imageOnly
        button.target = self
        button.action = #selector(statusItemClicked(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    /// Builds the menu-bar icon with Claude's orange + white palette so it
    /// reads as "Claude" at a glance instead of generic system colors.
    /// The icon is no longer template-rendered (so the explicit colors stick
    /// in both light and dark menu bars).
    private func makeBrandedIcon(symbolName: String) -> NSImage? {
        let config = NSImage.SymbolConfiguration(paletteColors: [Self.claudeOrange, .white])
        let image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Claude Usage")?
            .withSymbolConfiguration(config)
        image?.isTemplate = false
        return image
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        if popover.isShown {
            popover.performClose(sender)
        } else {
            // Refresh on every popover open so the user sees current data.
            onRefreshRequested()
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    // MARK: - Appearance

    private func applyMenuBarAppearance(for snapshot: UsageSnapshot?) {
        guard let button = statusItem.button else { return }
        // Error states keep the warning triangle (system orange).
        if let snapshot, snapshot.state != .ok {
            let warning = NSImage(
                systemSymbolName: "exclamationmark.triangle.fill",
                accessibilityDescription: "Claude Usage — setup needed"
            )
            warning?.isTemplate = false
            button.image = warning
            button.contentTintColor = .systemOrange
            return
        }
        // OK state: branded orange + white timer, never tinted by usage.
        button.image = makeBrandedIcon(symbolName: Self.menuBarSymbolName)
        button.contentTintColor = nil
    }

    // MARK: - Popover

    private func rebuildPopoverContent() {
        let view = PopoverView(model: model, onRefreshRequested: onRefreshRequested)
        let hosting = NSHostingController(rootView: view)
        // Tell NSPopover to size to the SwiftUI content's intrinsic height
        // instead of using its (much larger) default. Without this the
        // popover stretches and SwiftUI distributes the extra space as huge
        // gaps between rows.
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
    }
}
