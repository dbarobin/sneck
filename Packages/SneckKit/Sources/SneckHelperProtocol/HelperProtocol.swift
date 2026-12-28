import Foundation

public enum HelperConstants {
    public static let label = "io.github.dbarobin.sneck.helper"
    public static let toolPath = "/Library/PrivilegedHelperTools/\(label)"
    public static let plistPath = "/Library/LaunchDaemons/\(label).plist"
    /// Exists while Sneck keeps the Mac awake with its lid closed, to undo it after a crash.
    public static let sleepMarkerPath = "/Library/PrivilegedHelperTools/\(label).sleep-disabled"
    /// Raise this when the helper changes, so the app offers to update it.
    public static let version = 1
}

public enum PowerMode: Int, CaseIterable, Sendable { case automatic = 0, low = 1, high = 2 }

/// Everything the root helper can do. No strings, paths or commands cross this boundary.
@objc public protocol HelperXPC {
    func version(reply: @escaping @Sendable (Int) -> Void)
    func setPowerMode(_ mode: Int, reply: @escaping @Sendable (Bool) -> Void)
    /// Undone automatically when the connection that asked for it closes.
    func setSleepDisabled(_ disabled: Bool, reply: @escaping @Sendable (Bool) -> Void)
    func uninstall(reply: @escaping @Sendable (Bool) -> Void)
}

/// Arguments and output of `/usr/bin/pmset`.
public enum Pmset {
    public static let path = "/usr/bin/pmset"

    /// Macs with a High Power mode list `powermode`, the others `lowpowermode`.
    public static func usesPowerMode(customOutput: String) -> Bool {
        value(of: "powermode", in: customOutput) != nil
    }

    public static func arguments(for mode: PowerMode, customOutput: String) -> [String]? {
        if usesPowerMode(customOutput: customOutput) { return ["-a", "powermode", String(mode.rawValue)] }
        guard mode != .high, value(of: "lowpowermode", in: customOutput) != nil else { return nil }
        return ["-a", "lowpowermode", String(mode.rawValue)]
    }

    public static func arguments(sleepDisabled: Bool) -> [String] {
        ["-a", "disablesleep", sleepDisabled ? "1" : "0"]
    }

    /// The mode of one power source in `pmset -g custom`.
    public static func mode(customOutput: String, onBattery: Bool) -> PowerMode? {
        let section = self.section(customOutput, onBattery ? "Battery Power" : "AC Power") ?? customOutput
        let raw = value(of: "powermode", in: section) ?? value(of: "lowpowermode", in: section)
        return raw.flatMap(PowerMode.init)
    }

    public static func supportedModes(capabilities: String, customOutput: String) -> [PowerMode] {
        let names = Set(capabilities.split(whereSeparator: \.isWhitespace))
        let hasLow = names.contains("lowpowermode") || value(of: "lowpowermode", in: customOutput) != nil
        let hasHigh = names.contains("highpowermode") && usesPowerMode(customOutput: customOutput)
        return hasLow ? [.low, .automatic] + (hasHigh ? [.high] : []) : []
    }

    public static func isSleepDisabled(liveOutput: String) -> Bool {
        value(of: "SleepDisabled", in: liveOutput) == 1
    }

    private static func section(_ text: String, _ name: String) -> String? {
        guard let start = text.range(of: "\(name):") else { return nil }
        let rest = text[start.upperBound...].split(separator: "\n", omittingEmptySubsequences: false)
        return rest.dropFirst().prefix { $0.first?.isWhitespace == true }.joined(separator: "\n")
    }

    private static func value(of key: String, in text: String) -> Int? {
        for line in text.split(separator: "\n") {
            let words = line.split(whereSeparator: \.isWhitespace)
            if words.count >= 2, words[0] == key { return Int(words[1]) }
        }
        return nil
    }
}
