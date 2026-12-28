import AppKit
import Observation
import SneckCore
import SwiftUI

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var popover: NSPopover?
    private var closedAt = Date.distantPast

    init(model: AppModel) {
        self.model = model
        super.init()
        item.autosaveName = "Sneck"
        item.button?.target = self
        item.button?.action = #selector(toggle)
        item.button?.sendAction(on: [.leftMouseDown, .rightMouseDown])
        model.closePanel = { [weak self] in self?.popover?.performClose(nil) }
        followIcon()
        #if DEBUG
        if CommandLine.arguments.contains("--open-panel") { Task { await openForMeasuring() } }
        if CommandLine.arguments.contains("--open-preferences") {
            Task {
                for tab in PreferencesTab.allCases {
                    try? await Task.sleep(for: .seconds(1.5))
                    model.showPreferences(tab)
                }
                try? await Task.sleep(for: .seconds(1.5))
                NSApp.keyWindow?.performClose(nil)
            }
        }
        #endif
    }

    private func followIcon() {
        withObservationTracking {
            item.button?.image = model.preferences.menuBarIcon.image
        } onChange: { [weak self] in
            Task { @MainActor in self?.followIcon() }
        }
    }

    #if DEBUG
    /// Shows the panel for a few seconds without the icon, which macOS hides when the menu bar is full.
    private func openForMeasuring() async {
        let anchor = NSWindow(contentRect: NSRect(x: 600, y: 900, width: 20, height: 20), styleMask: .borderless, backing: .buffered, defer: false)
        anchor.isReleasedWhenClosed = false
        anchor.orderFrontRegardless()
        try? await Task.sleep(for: .seconds(2))
        if let view = anchor.contentView { open(from: view) }
        try? await Task.sleep(for: .seconds(6))
        popover?.performClose(nil)
        anchor.orderOut(nil)
    }
    #endif

    @objc private func toggle() {
        if let popover, popover.isShown { return popover.performClose(nil) }
        // The click that closes the panel must not open it again.
        guard let button = item.button, closedAt.timeIntervalSinceNow < -0.2 else { return }
        open(from: button)
    }

    private func open(from button: NSView) {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = false
        popover.delegate = self
        let screenHeight = button.window?.screen?.visibleFrame.height ?? 800
        let content = NSHostingController(rootView: DashboardView(model: model, maxListHeight: screenHeight - 110))
        content.sizingOptions = .preferredContentSize
        popover.contentViewController = content
        self.popover = popover
        model.permissions.refresh()
        model.store.panelDidOpen()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) {
        closedAt = .now
        model.store.panelDidClose()
        // The views use most of the memory, so build them again next time.
        popover?.contentViewController = nil
        popover = nil
        Memory.trimSoon()
    }
}
