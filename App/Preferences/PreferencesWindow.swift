import AppKit
import SneckCore
import SwiftUI

enum PreferencesTab: Int, CaseIterable {
    case general, customize, shortcuts, about

    @MainActor var title: String {
        switch self {
        case .general: tr("tab.general")
        case .customize: tr("tab.customize")
        case .shortcuts: tr("tab.shortcuts")
        case .about: tr("tab.about")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .customize: "switch.2"
        case .shortcuts: "command"
        case .about: "info.circle"
        }
    }

    @MainActor @ViewBuilder
    func view(_ model: AppModel) -> some View {
        switch self {
        case .general: GeneralView(model: model)
        case .customize: CustomizeView(model: model)
        case .shortcuts: ShortcutsView(model: model)
        case .about: AboutView(model: model)
        }
    }

    static let size = CGSize(width: 660, height: 520)
}

@MainActor
final class PreferencesWindowController: NSObject, NSWindowDelegate, NSToolbarDelegate {
    private unowned let model: AppModel
    private var window: NSWindow?
    private var tab = PreferencesTab.general

    init(model: AppModel) { self.model = model }

    func show(_ tab: PreferencesTab) {
        if window == nil { makeWindow() }
        select(tab)
        model.permissions.refresh()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: PreferencesTab.size),
                              styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.toolbarStyle = .preference
        window.delegate = self
        self.window = window
        rebuildToolbar()
        window.center()
        followLanguage()
    }

    private func rebuildToolbar() {
        let toolbar = NSToolbar(identifier: "Preferences")
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        window?.toolbar = toolbar
        window?.title = tr("preferences.title")
        toolbar.selectedItemIdentifier = Self.identifier(tab)
    }

    private func followLanguage() {
        withObservationTracking { _ = model.preferences.language } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, self.window != nil else { return }
                self.rebuildToolbar()
                self.followLanguage()
            }
        }
    }

    private func select(_ tab: PreferencesTab) {
        self.tab = tab
        window?.toolbar?.selectedItemIdentifier = Self.identifier(tab)
        let view = tab.view(model).frame(width: PreferencesTab.size.width, height: PreferencesTab.size.height)
        window?.contentView = NSHostingView(rootView: view)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
        Memory.trimSoon()
    }

    func windowDidBecomeKey(_ notification: Notification) { model.permissions.refresh() }

    // MARK: Toolbar

    private nonisolated static func identifier(_ tab: PreferencesTab) -> NSToolbarItem.Identifier { .init(String(tab.rawValue)) }
    private static let identifiers = PreferencesTab.allCases.map { identifier($0) }
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { Self.identifiers }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { Self.identifiers }
    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { Self.identifiers }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let tab = Int(identifier.rawValue).flatMap(PreferencesTab.init) else { return nil }
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = tab.title
        item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.title)
        item.target = self
        item.action = #selector(choose(_:))
        return item
    }

    @objc private func choose(_ sender: NSToolbarItem) {
        if let tab = Int(sender.itemIdentifier.rawValue).flatMap(PreferencesTab.init) { select(tab) }
    }
}
