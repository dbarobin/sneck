import AppKit
import SneckCore
import SneckSystem

@MainActor
enum DisplaySwitches {
    static func hardware(_ descriptor: SwitchDescriptor, _ toggle: SystemToggle, unsupported: String,
                         observe: BasicSwitch.Observer? = nil) -> BasicSwitch {
        BasicSwitch(descriptor, observe: observe, read: {
            guard let isOn = await offMain({ toggle.read() }) else { return .unsupported(unsupported) }
            return SwitchSnapshot(isOn: isOn)
        }, write: { on in
            guard await offMain({ toggle.write(on) }) else { throw SwitchError.failed(messageKey: "error.system") }
        })
    }

    static func nightShift(_ descriptor: SwitchDescriptor) -> BasicSwitch {
        hardware(descriptor, .nightShift, unsupported: "unsupported.nightShift", observe: { onChange in
            Session.observeNightShift { Task { @MainActor in onChange() } }
        })
    }

    static func displaySleep(_ descriptor: SwitchDescriptor, _ services: Services) -> BasicSwitch {
        BasicSwitch(action: descriptor) {
            // Without a pause, releasing the mouse or shortcut wakes the display again.
            try? await Task.sleep(for: .milliseconds(600))
            try await services.runner.check("/usr/bin/pmset", ["displaysleepnow"])
        }
    }

    static func screenSaver(_ descriptor: SwitchDescriptor) -> BasicSwitch {
        BasicSwitch(action: descriptor) {
            let url = URL(fileURLWithPath: "/System/Library/CoreServices/ScreenSaverEngine.app")
            try? await Task.sleep(for: .milliseconds(400))
            _ = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}

/// Switches between two resolutions, or picks any from the menu.
@MainActor
final class ResolutionSwitch: SwitchItem {
    static let confirmationSeconds = 15

    let descriptor: SwitchDescriptor
    private let settings: SwitchSettings
    private let display: any DisplayControlling
    private let prompts: any Prompting

    init(_ descriptor: SwitchDescriptor, settings: SwitchSettings, prompts: any Prompting,
         display: any DisplayControlling = SystemDisplay()) {
        self.descriptor = descriptor
        self.settings = settings
        self.prompts = prompts
        self.display = display
    }

    func snapshot() async -> SwitchSnapshot {
        let modes = display.modes, current = display.currentMode
        guard modes.count > 1, let current else { return .unsupported("unsupported.resolution") }
        return SwitchSnapshot(isOn: current.id == settings.preferredMode, subtitle: current.title,
                              options: modes.map { SwitchOption(id: $0.id, title: $0.title, isSelected: $0 == current) })
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) { display.observe(onChange) }

    func perform(_ intent: SwitchIntent) async throws {
        let modes = display.modes
        func mode(_ id: String?) -> DisplayMode? { modes.first { $0.id == id } }
        switch intent {
        case .set(true), .trigger:
            guard let preferred = mode(settings.preferredMode) else { throw SwitchError.configurationRequired }
            let before = display.currentMode?.id
            try await change(to: preferred)
            settings.usualMode = before
        case .set(false):
            guard let usual = mode(settings.usualMode) else { throw SwitchError.configurationRequired }
            try await change(to: usual)
        case .select(let id):
            guard let chosen = mode(id) else { return }
            try await change(to: chosen)
        }
    }

    /// Goes back unless the change is confirmed, in case the picture is unusable.
    private func change(to mode: DisplayMode) async throws {
        guard let before = display.currentMode, before != mode else { return }
        try display.use(mode, permanently: false)
        let keep = await prompts.confirm(title: tr("resolution.confirm.title"), message: tr("resolution.confirm.message", mode.title),
                                         button: tr("resolution.confirm.button"), timeout: Self.confirmationSeconds)
        try display.use(keep ? mode : before, permanently: true)
        if !keep { throw SwitchError.cancelled }
    }
}
