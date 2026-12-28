import SneckCore
import SneckSystem

extension SwitchID {
    public static let keepAwake: SwitchID = "keepAwake"
    public static let headphones: SwitchID = "headphones"
    public static let charging: SwitchID = "charging"
    public static let resolution: SwitchID = "resolution"
    public static let xcodeCache: SwitchID = "xcodeCache"
    public static let emptyTrash: SwitchID = "emptyTrash"
    public static let doNotDisturb: SwitchID = "doNotDisturb"
    public static let screenClean: SwitchID = "screenClean"
    public static let lockKeyboard: SwitchID = "lockKeyboard"
    public static let lowPower: SwitchID = "lowPower"
    public static let energyMode: SwitchID = "energyMode"
}

extension SwitchRegistry {
    /// All 29 switches, in their default order. To add one, register it here and add its title
    /// to Localizable.xcstrings.
    public static func standard(_ services: Services) -> SwitchRegistry {
        typealias D = SwitchDescriptor
        let settings = services.settings
        let powerMode = PowerModeService(runner: services.runner, helper: services.helper)
        var registry = SwitchRegistry()

        // On the panel from the start
        registry.register(D(.keepAwake, .power, symbol: "cup.and.saucer.fill", enabledByDefault: true)) {
            KeepAwakeSwitch($0, settings: settings, helper: services.helper)
        }
        registry.register(D("darkMode", .appearance, symbol: "moon.stars.fill", enabledByDefault: true)) {
            AppearanceSwitches.darkMode($0, services)
        }
        registry.register(D(.headphones, .devices, symbol: "headphones", enabledByDefault: true)) {
            HeadphonesSwitch($0, settings: settings, isAllowed: { services.permissions.bluetoothAllowed })
        }
        registry.register(D("trueTone", .power, symbol: "sun.max.fill", enabledByDefault: true)) {
            DisplaySwitches.hardware($0, .trueTone, unsupported: "unsupported.trueTone")
        }
        registry.register(D(.screenClean, .maintenance, symbol: "sparkles.tv.fill", enabledByDefault: true)) {
            InputLockSwitch($0, .everything, services)
        }
        registry.register(D("lockScreen", .maintenance, .action, symbol: "lock.fill", enabledByDefault: true)) {
            CleanupSwitches.lockScreen($0, services)
        }
        registry.register(D(.emptyTrash, .maintenance, .action, symbol: "trash.fill", enabledByDefault: true)) {
            CleanupSwitches.emptyTrash($0, services)
        }
        registry.register(D("emptyPasteboard", .maintenance, .action, symbol: "clipboard.fill", enabledByDefault: true)) {
            CleanupSwitches.emptyPasteboard($0)
        }

        // Appearance and desktop
        registry.register(D("hideDesktopIcons", .appearance, symbol: "square.grid.3x3.fill")) {
            AppearanceSwitches.desktopItem($0, services, standard: "StandardHideDesktopIcons", stage: "HideDesktop")
        }
        registry.register(D("hideWidgets", .appearance, symbol: "rectangle.3.group.fill")) {
            AppearanceSwitches.desktopItem($0, services, standard: "StandardHideWidgets", stage: "StageManagerHideWidgets")
        }
        registry.register(D("stageManager", .appearance, symbol: "squares.leading.rectangle.fill")) {
            AppearanceSwitches.stageManager($0, services)
        }
        registry.register(D("showHiddenFiles", .appearance, symbol: "eye.fill")) { AppearanceSwitches.hiddenFiles($0, services) }
        registry.register(D("hideWindows", .appearance, symbol: "macwindow")) { HideWindowsSwitch($0, settings: settings) }
        registry.register(D("hideDock", .appearance, symbol: "dock.rectangle")) { AppearanceSwitches.hideDock($0, services) }
        registry.register(D("hideMenuBar", .appearance, symbol: "menubar.rectangle")) { AppearanceSwitches.hideMenuBar($0, services) }

        // Displays and power
        registry.register(D("nightShift", .power, symbol: "sunset.fill")) { DisplaySwitches.nightShift($0) }
        registry.register(D("displaySleep", .power, .action, symbol: "display")) { DisplaySwitches.displaySleep($0, services) }
        registry.register(D("screenSaver", .power, .action, symbol: "sparkles")) { DisplaySwitches.screenSaver($0) }
        registry.register(D(.resolution, .power, symbol: "arrow.up.left.and.arrow.down.right")) {
            ResolutionSwitch($0, settings: settings, prompts: services.prompts)
        }
        registry.register(D(.lowPower, .power, symbol: "battery.25percent")) { PowerModeSwitches.lowPower($0, powerMode) }
        registry.register(D(.energyMode, .power, symbol: "gauge.with.dots.needle.67percent")) { EnergyModeSwitch($0, powerMode) }
        registry.register(D(.charging, .power, symbol: "battery.100percent.bolt")) { ChargingSwitch($0, settings: settings) }

        // Devices
        registry.register(D("muteMicrophone", .devices, symbol: "mic.slash.fill")) { InputSwitches.muteMicrophone($0) }
        registry.register(D("playMusic", .devices, symbol: "music.note")) { PlayMusicSwitch($0, scripting: services.scripting) }
        registry.register(D("reverseScrolling", .devices, symbol: "computermouse.fill")) { InputSwitches.reverseScrolling($0, services) }
        registry.register(D(.doNotDisturb, .devices, symbol: "bell.slash.fill")) {
            DoNotDisturbSwitch($0, settings: settings, runner: services.runner)
        }

        // Maintenance
        registry.register(D(.lockKeyboard, .maintenance, symbol: "keyboard.fill")) { InputLockSwitch($0, .keyboard, services) }
        registry.register(D("ejectDisk", .maintenance, .action, symbol: "eject.fill")) { EjectDiskSwitch($0) }
        registry.register(D(.xcodeCache, .maintenance, .action, symbol: "hammer.fill")) { XcodeCacheSwitch($0, services) }
        return registry
    }
}
