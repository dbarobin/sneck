import Foundation
import SneckBridge

/// Closures over `SneckBridge`, so that tests can replace them.
public struct SystemToggle: Sendable {
    /// `nil` when this Mac or macOS version does not offer the setting.
    public let read: @Sendable () -> Bool?
    public let write: @Sendable (Bool) -> Bool
    public init(read: @escaping @Sendable () -> Bool?, write: @escaping @Sendable (Bool) -> Bool) {
        self.read = read
        self.write = write
    }

    public static let darkMode = SystemToggle(read: { state(SNKDarkModeGet()) }, write: { SNKDarkModeSet($0) })
    public static let dock = SystemToggle(read: { state(SNKDockAutohideGet()) }, write: { SNKDockAutohideSet($0) })
    public static let menuBar = SystemToggle(read: { state(SNKMenuBarAutohideGet()) }, write: { SNKMenuBarAutohideSet($0) })
    public static let trueTone = SystemToggle(read: { state(SNKTrueToneGet()) }, write: { SNKTrueToneSet($0) })
    public static let nightShift = SystemToggle(read: { state(SNKNightShiftGet()) }, write: { SNKNightShiftSet($0) })

    private static func state(_ state: SNKState) -> Bool? { state == .unavailable ? nil : state == .on }
}

public protocol ChargeLimiting: Sendable {
    var isSupported: Bool { get }
    /// The active limit, 0 when there is none, `nil` when it cannot be read.
    func current() -> Int?
    func choices() -> [Int]
    /// `nil` turns the limit off.
    func set(_ percent: Int?) -> Bool
}

/// The charge limit built into macOS 26.4 and later on Apple silicon. Its calls block.
public struct SystemChargeLimit: ChargeLimiting {
    public init() {}
    public var isSupported: Bool { SNKChargeLimitSupported() }
    public func current() -> Int? {
        let value = SNKChargeLimitGet()
        return value < 0 ? nil : value
    }
    public func choices() -> [Int] { SNKChargeLimitChoices().map(\.intValue).filter { $0 < 100 }.sorted() }
    public func set(_ percent: Int?) -> Bool { SNKChargeLimitSet(percent ?? 0) }
}

public enum Session {
    public static func lockScreen() -> Bool { SNKLockScreen() }
    public static func setNaturalScrolling(_ on: Bool) -> Bool { SNKNaturalScrollingSet(on) }
    public static func observeNightShift(_ handler: @escaping @Sendable () -> Void) { SNKNightShiftObserve(handler) }
}
