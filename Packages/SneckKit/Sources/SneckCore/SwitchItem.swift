import Foundation

public struct SwitchID: RawRepresentable, Hashable, Codable, Sendable, ExpressibleByStringLiteral {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { rawValue = value }
}

public enum SwitchCategory: String, CaseIterable, Sendable {
    case appearance, power, devices, maintenance
}

public enum SwitchKind: Sendable { case toggle, action }

public enum Permission: Hashable, Sendable {
    /// Accessibility, called "System & App Protection Override" from macOS 27.3.
    case inputControl
    case automation(bundleID: String)
    case bluetooth
    case helper
}

public struct SwitchDescriptor: Identifiable, Sendable {
    public let id: SwitchID
    public let category: SwitchCategory
    public let kind: SwitchKind
    public let symbol: String
    public let enabledByDefault: Bool

    public init(_ id: SwitchID, _ category: SwitchCategory, _ kind: SwitchKind = .toggle,
                symbol: String, enabledByDefault: Bool = false) {
        self.id = id
        self.category = category
        self.kind = kind
        self.symbol = symbol
        self.enabledByDefault = enabledByDefault
    }

    public var titleKey: String { "switch.\(id.rawValue)" }
    /// One sentence on what the switch does.
    public var infoKey: String { "info.\(id.rawValue)" }
}

public enum Availability: Equatable, Sendable {
    case available
    /// The hardware or macOS version cannot do this. `reasonKey` is a localization key.
    case unsupported(reasonKey: String)
}

public struct SwitchOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let isSelected: Bool
    /// Starts a new section in the menu.
    public let separated: Bool

    public init(id: String, title: String, isSelected: Bool, separated: Bool = false) {
        self.id = id
        self.title = title
        self.isSelected = isSelected
        self.separated = separated
    }
}

/// The complete state of a switch, as read from the system. Views render it and infer nothing.
public struct SwitchSnapshot: Equatable, Sendable {
    public var availability: Availability
    /// `nil` when macOS does not let the app read the state. The row then acts as a button.
    public var isOn: Bool?
    public var title: String?
    public var subtitle: String?
    public var options: [SwitchOption]

    public init(isOn: Bool? = false, title: String? = nil, subtitle: String? = nil,
                options: [SwitchOption] = [], availability: Availability = .available) {
        self.isOn = isOn
        self.title = title
        self.subtitle = subtitle
        self.options = options
        self.availability = availability
    }

    public static func unsupported(_ reasonKey: String) -> SwitchSnapshot {
        SwitchSnapshot(availability: .unsupported(reasonKey: reasonKey))
    }
}

public enum SwitchIntent: Equatable, Sendable {
    case set(Bool)
    case trigger
    case select(optionID: String)
}

public enum SwitchError: Error, Equatable, Sendable {
    case permissionRequired(Permission)
    /// The switch needs a choice first, such as which headphones to use.
    case configurationRequired
    /// The system reports a different state than the one just requested.
    case verificationFailed
    case cancelled
    /// `messageKey` is a localization key, `detail` is shown as is.
    case failed(messageKey: String, detail: String? = nil)
}

@MainActor
public protocol SwitchItem: AnyObject {
    var descriptor: SwitchDescriptor { get }
    func snapshot() async -> SwitchSnapshot
    func perform(_ intent: SwitchIntent) async throws
    /// Turns the switch back on after a restart of the app, if it was on. Only for states that
    /// end when the app quits; macOS keeps all others by itself.
    func restore() async
    /// Calls `onChange` when the system state changes from outside.
    func startObserving(_ onChange: @escaping @MainActor () -> Void)
    /// How often to re-read the state while the panel is visible. `nil` relies on events alone.
    var visiblePollInterval: Duration? { get }
}

extension SwitchItem {
    public func restore() async {}
    public func startObserving(_ onChange: @escaping @MainActor () -> Void) {}
    public var visiblePollInterval: Duration? { nil }
}
