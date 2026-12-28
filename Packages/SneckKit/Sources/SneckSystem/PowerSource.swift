import Foundation
import IOKit.ps
import IOKit.pwr_mgt
import SneckCore

public struct Battery: Sendable, Equatable {
    public let percent: Int
    public let isDischarging: Bool
    public init(percent: Int, isDischarging: Bool) { self.percent = percent; self.isDischarging = isDischarging }

    /// `nil` on a Mac without a built-in battery.
    public static func current() -> Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let level = details[kIOPSCurrentCapacityKey] as? Int, let full = details[kIOPSMaxCapacityKey] as? Int, full > 0 else { continue }
            return Battery(percent: level * 100 / full,
                           isDischarging: details[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue)
        }
        return nil
    }
}

@MainActor
public protocol WakeKeeping: AnyObject {
    var isActive: Bool { get }
    func start(allowDisplaySleep: Bool) throws
    func stop()
}

/// macOS releases the assertion by itself if the app quits.
@MainActor
public final class PowerAssertion: WakeKeeping {
    private var id: IOPMAssertionID?
    public init() {}
    public var isActive: Bool { id != nil }

    public func start(allowDisplaySleep: Bool) throws {
        stop()
        let type = allowDisplaySleep ? kIOPMAssertPreventUserIdleSystemSleep : kIOPMAssertPreventUserIdleDisplaySleep
        var new = IOPMAssertionID(0)
        let result = IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                 "Sneck: Keep Awake" as CFString, &new)
        guard result == kIOReturnSuccess else { throw SwitchError.failed(messageKey: "error.keepAwake") }
        id = new
    }

    public func stop() {
        if let id { IOPMAssertionRelease(id) }
        id = nil
    }
}
