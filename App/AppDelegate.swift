import AppKit
import SneckCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel?
    private var statusBar: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        #if DEBUG
        if let index = CommandLine.arguments.firstIndex(of: "--snapshots"), CommandLine.arguments.count > index + 1 {
            Task { await Snapshots.write(to: URL(filePath: CommandLine.arguments[index + 1])); exit(0) }
            return
        }
        #endif
        let model = AppModel()
        self.model = model
        statusBar = StatusBarController(model: model)
        model.start()
    }

    /// Opening the app again, for example from Finder, shows its settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        model?.showPreferences(.general)
        return false
    }
}

/// Never visible for a menu bar app, but it makes ⌘W, ⌘Q and the editing shortcuts work.
@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let submenu = NSMenu(title: title)
            for (title, action, key) in items { submenu.addItem(withTitle: title, action: action, keyEquivalent: key) }
            let item = NSMenuItem()
            item.submenu = submenu
            menu.addItem(item)
        }
        add("Sneck", [("Quit", #selector(NSApplication.terminate(_:)), "q")])
        add("Edit", [("Copy", #selector(NSText.copy(_:)), "c"), ("Select All", #selector(NSText.selectAll(_:)), "a")])
        add("Window", [("Close", #selector(NSWindow.performClose(_:)), "w")])
        return menu
    }
}
