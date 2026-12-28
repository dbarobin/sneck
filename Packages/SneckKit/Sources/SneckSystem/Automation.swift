import AppKit
import SneckCore

public protocol Scripting: Sendable {
    /// Whether the app may already control `bundleID`. Never shows a prompt.
    func isAllowed(_ bundleID: String) async -> Bool
    func run(_ source: String, controlling bundleID: String) async throws -> String
}

/// AppleScript through `osascript`, so a slow or prompting script cannot block the interface.
/// macOS attributes the request to Sneck, the process that started it.
public struct SystemScripting: Scripting {
    let runner: any ProcessRunning
    public init(runner: any ProcessRunning) { self.runner = runner }

    public func isAllowed(_ bundleID: String) async -> Bool {
        await offMain {
            let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
            return AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false) == noErr
        }
    }

    public func run(_ source: String, controlling bundleID: String) async throws -> String {
        let result = try await runner.run("/usr/bin/osascript", ["-e", source])
        if result.status == 0 { return result.output.trimmingCharacters(in: .whitespacesAndNewlines) }
        if result.error.contains("(-1743)") { throw SwitchError.permissionRequired(.automation(bundleID: bundleID)) }
        if result.error.contains("(-128)") { throw SwitchError.cancelled }
        throw SwitchError.failed(messageKey: "error.script", detail: result.error.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
