import Foundation

/// Other apps' preferences.
public protocol DefaultsStoring: Sendable {
    func bool(_ key: String, _ domain: String) -> Bool?
    func string(_ key: String, _ domain: String) -> String?
    func set(_ value: Bool, _ key: String, _ domain: String)
}

public struct SystemDefaults: DefaultsStoring {
    public static let global = kCFPreferencesAnyApplication as String
    public init() {}

    private func value(_ key: String, _ domain: String) -> CFPropertyList? {
        CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return CFPreferencesCopyValue(key as CFString, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }

    public func bool(_ key: String, _ domain: String) -> Bool? {
        switch value(key, domain) {
        case let number as NSNumber: number.boolValue
        case let text as String: ["1", "yes", "true"].contains(text.lowercased())
        default: nil
        }
    }

    public func string(_ key: String, _ domain: String) -> String? { value(key, domain) as? String }

    public func set(_ value: Bool, _ key: String, _ domain: String) {
        CFPreferencesSetValue(key as CFString, value as CFBoolean, domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        CFPreferencesSynchronize(domain as CFString, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
    }
}
