import AppKit
import CoreBluetooth
import Observation
import SneckBridge
import SneckCore

@MainActor @Observable
public final class PermissionCenter {
    public enum InputControl: Sendable { case granted, chosenAppsOnly, denied }

    public private(set) var inputControl: InputControl = .denied
    @ObservationIgnored private var bluetoothPrompt: CBCentralManager?

    public init() { refresh() }

    public func refresh() {
        let now: InputControl = SNKTrustedForAllApps() ? .granted : AXIsProcessTrusted() ? .chosenAppsOnly : .denied
        if now != inputControl { inputControl = now }
    }

    private static let version = ProcessInfo.processInfo.operatingSystemVersion
    public static let usesOverridePane = version.majorVersion > 27 || (version.majorVersion == 27 && version.minorVersion >= 3)

    /// The name System Settings uses on this version of macOS.
    public static var inputControlName: String {
        if usesOverridePane { return tr("permission.name.override") }
        return tr(version.majorVersion == 27 ? "permission.name.deviceControl" : "permission.name.accessibility")
    }

    public func requestInputControl() {
        if Self.usesOverridePane {
            // Shows nothing, but lists Sneck under "Recently Requested" in System Settings.
            CGRequestPostEventAccess()
        } else {
            AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
        open("Privacy_Accessibility")
    }

    public var bluetoothAllowed: Bool { CBManager.authorization == .allowedAlways }

    /// Creating a manager is what makes macOS ask.
    public func requestBluetooth() {
        if CBManager.authorization == .notDetermined {
            bluetoothPrompt = CBCentralManager()
        } else {
            open("Privacy_Bluetooth")
        }
    }

    public func openAutomationSettings() { open("Privacy_Automation") }

    private func open(_ pane: String) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") else { return }
        NSWorkspace.shared.open(url)
    }
}
