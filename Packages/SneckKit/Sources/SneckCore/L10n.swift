import Foundation
import Observation

/// Strings in the language chosen in Preferences, which can differ from the system's.
/// Reading one inside a SwiftUI view makes the view update when the language changes.
@MainActor @Observable
public final class L10n {
    public static let shared = L10n()

    public private(set) var locale: Locale = .current
    private var bundle: Bundle = .main

    public func use(_ language: AppLanguage) {
        let code = language == .system
            ? Bundle.preferredLocalizations(from: ["en", "zh-Hans"], forPreferences: Locale.preferredLanguages).first ?? "en"
            : language.rawValue
        bundle = Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
        locale = Locale(identifier: code)
    }

    public func string(_ key: String, _ arguments: [any CVarArg]) -> String {
        let format = bundle.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? format : String(format: format, locale: locale, arguments: arguments)
    }
}

@MainActor
public func tr(_ key: String, _ arguments: any CVarArg...) -> String { L10n.shared.string(key, arguments) }
