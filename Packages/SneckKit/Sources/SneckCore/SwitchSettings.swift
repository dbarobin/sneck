import Foundation
import Observation

/// Options of individual switches, edited in Customize.
@MainActor @Observable
public final class SwitchSettings {
    @ObservationIgnored private let defaults: UserDefaults

    // Keep Awake
    /// Seconds, 0 means indefinitely.
    public var keepAwakeDuration: Int { didSet { save(keepAwakeDuration, "keepAwake.duration") } }
    public var keepAwakeWithLidClosed: Bool { didSet { save(keepAwakeWithLidClosed, "keepAwake.lid") } }
    public var keepAwakeAllowsDisplaySleep: Bool { didSet { save(keepAwakeAllowsDisplaySleep, "keepAwake.displaySleep") } }
    /// When the current session ends, `.distantFuture` if never, and `nil` while the switch is off.
    public var keepAwakeUntil: Date? { didSet { save(keepAwakeUntil, "keepAwake.until") } }
    public var keepAwakeBatteryFloor: Int { didSet { save(keepAwakeBatteryFloor, "keepAwake.batteryFloor") } }

    // Hide Windows
    /// Bundle identifiers of the apps it has hidden.
    public var hiddenApps: [String] { didSet { save(hiddenApps, "hideWindows.apps") } }

    // Headphones
    public var headphonesAddress: String? { didSet { save(headphonesAddress, "headphones.address") } }
    public var headphonesName: String? { didSet { save(headphonesName, "headphones.name") } }
    public var headphonesTakeOutput: Bool { didSet { save(headphonesTakeOutput, "headphones.output") } }

    // Charging Protection
    public var chargeLimit: Int { didSet { save(chargeLimit, "charging.limit") } }

    // Screen Resolution
    public var preferredMode: String? { didSet { save(preferredMode, "resolution.preferred") } }
    public var usualMode: String? { didSet { save(usualMode, "resolution.usual") } }

    // Xcode Cache Clean
    public var cleansArchives: Bool { didSet { save(cleansArchives, "xcode.archives") } }
    public var cleansDeviceSupport: Bool { didSet { save(cleansDeviceSupport, "xcode.deviceSupport") } }

    // Everything that deletes
    public var confirmsDeletion: Bool { didSet { save(confirmsDeletion, "confirmsDeletion") } }

    // Screen Clean and Lock Keyboard. Minutes, 0 means no limit.
    public var inputLockLimit: Int { didSet { save(inputLockLimit, "inputLock.limit") } }

    // Do Not Disturb
    public var focusShortcut: String? { didSet { save(focusShortcut, "focus.shortcut") } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func bool(_ key: String, _ fallback: Bool) -> Bool { defaults.object(forKey: key) as? Bool ?? fallback }
        func int(_ key: String, _ fallback: Int) -> Int { defaults.object(forKey: key) as? Int ?? fallback }
        keepAwakeDuration = int("keepAwake.duration", 0)
        keepAwakeWithLidClosed = bool("keepAwake.lid", false)
        keepAwakeAllowsDisplaySleep = bool("keepAwake.displaySleep", false)
        keepAwakeUntil = defaults.object(forKey: "keepAwake.until") as? Date
        hiddenApps = defaults.stringArray(forKey: "hideWindows.apps") ?? []
        keepAwakeBatteryFloor = int("keepAwake.batteryFloor", 20)
        headphonesAddress = defaults.string(forKey: "headphones.address")
        headphonesName = defaults.string(forKey: "headphones.name")
        headphonesTakeOutput = bool("headphones.output", true)
        chargeLimit = int("charging.limit", 80)
        preferredMode = defaults.string(forKey: "resolution.preferred")
        usualMode = defaults.string(forKey: "resolution.usual")
        cleansArchives = bool("xcode.archives", false)
        cleansDeviceSupport = bool("xcode.deviceSupport", false)
        confirmsDeletion = bool("confirmsDeletion", true)
        inputLockLimit = int("inputLock.limit", 5)
        focusShortcut = defaults.string(forKey: "focus.shortcut")
    }

    private func save(_ value: Any?, _ key: String) { defaults.set(value, forKey: key) }
}
