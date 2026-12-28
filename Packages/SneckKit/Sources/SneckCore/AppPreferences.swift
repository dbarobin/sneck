import Foundation
import Observation

public enum AppLanguage: String, CaseIterable, Sendable { case system, en, zhHans = "zh-Hans" }
public enum AppAppearance: String, CaseIterable, Sendable { case system, light, dark }
public enum MenuBarIcon: String, CaseIterable, Sendable { case latch, toggle, lever, keeper }

/// A global shortcut: a virtual key code and Carbon modifier flags.
public struct KeyCombo: Codable, Hashable, Sendable {
    public let keyCode: UInt32
    public let modifiers: UInt32
    public init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

@MainActor @Observable
public final class AppPreferences {
    @ObservationIgnored private let defaults: UserDefaults

    public private(set) var order: [SwitchID] { didSet { save(order.map(\.rawValue), "order") } }
    public private(set) var enabled: Set<SwitchID> { didSet { save(enabled.map(\.rawValue).sorted(), "enabled") } }
    public var usageCount: Int { didSet { save(usageCount, "usageCount") } }
    public var language: AppLanguage { didSet { save(language.rawValue, "language") } }
    public var appearance: AppAppearance { didSet { save(appearance.rawValue, "appearance") } }
    public var menuBarIcon: MenuBarIcon { didSet { save(menuBarIcon.rawValue, "menuBarIcon") } }
    public private(set) var shortcuts: [SwitchID: KeyCombo] {
        didSet {
            let raw = Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.key.rawValue, $0.value) })
            save(try? JSONEncoder().encode(raw), "shortcuts")
        }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func value<T: RawRepresentable>(_ key: String, _ fallback: T) -> T where T.RawValue == String {
            defaults.string(forKey: key).flatMap { T(rawValue: $0) } ?? fallback
        }
        order = (defaults.stringArray(forKey: "order") ?? []).map { SwitchID(rawValue: $0) }
        enabled = Set((defaults.stringArray(forKey: "enabled") ?? []).map { SwitchID(rawValue: $0) })
        usageCount = defaults.integer(forKey: "usageCount")
        language = value("language", .system)
        appearance = value("appearance", .system)
        menuBarIcon = value("menuBarIcon", .latch)
        let raw = defaults.data(forKey: "shortcuts")
            .flatMap { try? JSONDecoder().decode([String: KeyCombo].self, from: $0) } ?? [:]
        shortcuts = Dictionary(uniqueKeysWithValues: raw.map { (SwitchID(rawValue: $0.key), $0.value) })
    }

    private func save(_ value: Any?, _ key: String) { defaults.set(value, forKey: key) }

    /// Appends switches this version introduces and drops ones it no longer has.
    func adopt(_ descriptors: [SwitchDescriptor]) {
        let known = descriptors.map(\.id)
        var seen = Set<SwitchID>()
        var merged = order.filter { known.contains($0) && seen.insert($0).inserted }
        let added = descriptors.filter { !seen.contains($0.id) }
        merged += added.map(\.id)
        if merged != order { order = merged }
        let nowEnabled = enabled.intersection(known).union(added.filter(\.enabledByDefault).map(\.id))
        if nowEnabled != enabled { enabled = nowEnabled }
    }

    public func setEnabled(_ id: SwitchID, _ isEnabled: Bool) {
        if isEnabled { enabled.insert(id) } else { enabled.remove(id) }
    }

    /// `destination` is an index in the list before the move, as SwiftUI's `onMove` reports it.
    public func move(from source: IndexSet, to destination: Int) {
        let moving = source.map { order[$0] }
        var result = order
        for index in source.reversed() { result.remove(at: index) }
        result.insert(contentsOf: moving, at: destination - source.filter { $0 < destination }.count)
        order = result
    }

    public func owner(of combo: KeyCombo) -> SwitchID? { shortcuts.first { $0.value == combo }?.key }
    public func setShortcut(_ combo: KeyCombo?, for id: SwitchID) { shortcuts[id] = combo }
}
