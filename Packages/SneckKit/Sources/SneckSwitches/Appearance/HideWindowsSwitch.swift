import AppKit
import SneckCore

@MainActor
protocol WindowedApp: AnyObject {
    var bundleIdentifier: String? { get }
    var isHidden: Bool { get }
    var isTerminated: Bool { get }
    func hide() -> Bool
    func unhide() -> Bool
}

extension NSRunningApplication: WindowedApp {}

/// Hides every other app, and brings back exactly those it hid.
@MainActor
final class HideWindowsSwitch: SwitchItem {
    let descriptor: SwitchDescriptor
    private let settings: SwitchSettings
    private let apps: @MainActor () -> [any WindowedApp]
    private var hidden: [any WindowedApp] {
        didSet {
            let ids = hidden.compactMap(\.bundleIdentifier)
            if settings.hiddenApps != ids { settings.hiddenApps = ids }
        }
    }

    init(_ descriptor: SwitchDescriptor, settings: SwitchSettings, apps: @escaping @MainActor () -> [any WindowedApp] = {
        NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0 != .current }
    }) {
        self.descriptor = descriptor
        self.settings = settings
        self.apps = apps
        // The apps stay hidden when Sneck quits, so it only has to recognize them again.
        hidden = apps().filter { $0.bundleIdentifier.map(settings.hiddenApps.contains) ?? false }
    }

    func snapshot() async -> SwitchSnapshot {
        hidden.removeAll(where: \.isTerminated)
        // Opening any of them again ends the state.
        if !hidden.allSatisfy(\.isHidden) { hidden = [] }
        return SwitchSnapshot(isOn: !hidden.isEmpty)
    }

    func perform(_ intent: SwitchIntent) async throws {
        guard case .set(let hide) = intent else { return }
        if hide {
            let targets = apps().filter { !$0.isHidden }
            guard !targets.isEmpty else { throw SwitchError.failed(messageKey: "error.noWindows") }
            targets.forEach { _ = $0.hide() }
            for _ in 0..<10 where !targets.allSatisfy(\.isHidden) { try? await Task.sleep(for: .milliseconds(50)) }
            // Some apps refuse; they are not ours to restore.
            hidden = targets.filter(\.isHidden)
        } else {
            hidden.forEach { _ = $0.unhide() }
            hidden = []
        }
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) {
        for name in [NSWorkspace.didUnhideApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated(onChange)
            }
        }
    }
}
