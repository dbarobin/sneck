import SneckCore
import SneckSystem

@MainActor
enum AppearanceSwitches {
    static let windowManager = "com.apple.WindowManager"
    static let systemEvents = "com.apple.systemevents"

    /// A private setter, with System Events as the fallback where it is missing.
    static func scripted(_ descriptor: SwitchDescriptor, _ toggle: SystemToggle, _ services: Services,
                         property: String, notifications: BasicSwitch.Observer?,
                         fallbackRead: @escaping @MainActor () -> Bool) -> BasicSwitch {
        BasicSwitch(descriptor, observe: notifications, read: {
            SwitchSnapshot(isOn: toggle.read() ?? fallbackRead())
        }, write: { on in
            if toggle.read() != nil, toggle.write(on) { return }
            _ = try await services.scripting.run("tell application \"System Events\" to tell \(property) to \(on)", controlling: systemEvents)
        })
    }

    static func darkMode(_ descriptor: SwitchDescriptor, _ services: Services, _ toggle: SystemToggle = .darkMode) -> BasicSwitch {
        scripted(descriptor, toggle, services, property: "appearance preferences to set dark mode",
                 notifications: Observe.distributed("AppleInterfaceThemeChangedNotification")) {
            services.defaults.string("AppleInterfaceStyle", SystemDefaults.global) == "Dark"
        }
    }

    static func hideMenuBar(_ descriptor: SwitchDescriptor, _ services: Services, _ toggle: SystemToggle = .menuBar) -> BasicSwitch {
        scripted(descriptor, toggle, services, property: "dock preferences to set autohide menu bar",
                 notifications: Observe.distributed("AppleInterfaceMenuBarHidingChangedNotification")) {
            services.defaults.bool("_HIHideMenuBar", SystemDefaults.global) ?? false
        }
    }

    static func hideDock(_ descriptor: SwitchDescriptor, _ services: Services, _ toggle: SystemToggle = .dock) -> BasicSwitch {
        scripted(descriptor, toggle, services, property: "dock preferences to set autohide",
                 notifications: Observe.distributed("com.apple.dock.prefchanged")) {
            services.defaults.bool("autohide", "com.apple.dock") ?? false
        }
    }

    /// Desktop icons and widgets have separate settings for Stage Manager and the normal desktop.
    /// The switch reads and changes the one in effect.
    static func desktopItem(_ descriptor: SwitchDescriptor, _ services: Services, standard: String, stage: String) -> BasicSwitch {
        let defaults = services.defaults
        func key() -> String { defaults.bool("GloballyEnabled", windowManager) == true ? stage : standard }
        return BasicSwitch(descriptor, read: {
            SwitchSnapshot(isOn: defaults.bool(key(), windowManager) ?? false)
        }, write: { on in
            defaults.set(on, key(), windowManager)
        })
    }

    static func stageManager(_ descriptor: SwitchDescriptor, _ services: Services) -> BasicSwitch {
        BasicSwitch(descriptor, read: {
            SwitchSnapshot(isOn: services.defaults.bool("GloballyEnabled", windowManager) ?? false)
        }, write: { on in
            services.defaults.set(on, "GloballyEnabled", windowManager)
        })
    }

    static func hiddenFiles(_ descriptor: SwitchDescriptor, _ services: Services) -> BasicSwitch {
        let finder = "com.apple.finder", key = "AppleShowAllFiles"
        return BasicSwitch(descriptor, read: {
            SwitchSnapshot(isOn: services.defaults.bool(key, finder) ?? false)
        }, write: { on in
            services.defaults.set(on, key, finder)
            // Finder reads this only at launch. macOS starts it again and it reopens its windows.
            try await services.runner.check("/usr/bin/killall", ["Finder"])
        })
    }
}
