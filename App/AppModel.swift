import AppKit
import Observation
import ServiceManagement
import SneckCore
import SneckSwitches
import SneckSystem

/// Connects the switches, the windows and the shortcuts, and turns errors into guidance.
@MainActor @Observable
final class AppModel {
    let preferences: AppPreferences
    let settings: SwitchSettings
    let permissions: PermissionCenter
    let store: SwitchStore
    let updates = UpdateChecker()
    /// A short-lived message below a switch's title.
    private(set) var messages: [SwitchID: String] = [:]
    var selectedSwitch: SwitchID?

    @ObservationIgnored let helper: HelperClient
    @ObservationIgnored let hotKeys = HotKeyCenter()
    @ObservationIgnored let dialogs = Dialogs()
    @ObservationIgnored private lazy var preferencesWindow = PreferencesWindowController(model: self)
    @ObservationIgnored private let hud = HUDController()
    @ObservationIgnored var closePanel: () -> Void = {}

    convenience init() {
        let settings = SwitchSettings(), permissions = PermissionCenter(), runner = SystemProcessRunner()
        self.init(preferences: AppPreferences(), settings: settings, permissions: permissions, helper: HelperClient(runner: runner)) { helper, dialogs in
            .standard(Services(settings: settings, permissions: permissions, runner: runner, defaults: SystemDefaults(),
                               scripting: SystemScripting(runner: runner), helper: helper, prompts: dialogs, lockPresenter: LockOverlayController()))
        }
    }

    init(preferences: AppPreferences, settings: SwitchSettings, permissions: PermissionCenter, helper: HelperClient,
         registry: (HelperClient, Dialogs) -> SwitchRegistry) {
        self.preferences = preferences
        self.settings = settings
        self.permissions = permissions
        self.helper = helper
        store = SwitchStore(registry: registry(helper, dialogs), preferences: preferences)
        L10n.shared.use(preferences.language)
    }

    func start() {
        applyAppearance()
        hotKeys.onPress = { [weak self] in self?.activate($0, fromShortcut: true) }
        for (id, combo) in preferences.shortcuts { _ = hotKeys.register(combo, for: id) }
        // Not when it was removed from the panel: nobody would see why the Mac stays awake.
        if preferences.enabled.contains(.keepAwake) { Task { await store.restore(.keepAwake) } }
    }

    // MARK: Switches

    func title(_ descriptor: SwitchDescriptor) -> String { tr(descriptor.titleKey) }

    func activate(_ id: SwitchID, fromShortcut: Bool = false) {
        run(id, fromShortcut: fromShortcut) { try await self.store.activate(id) }
    }

    func select(_ option: SwitchOption, for id: SwitchID) {
        run(id) { try await self.store.perform(.select(optionID: option.id), on: id) }
    }

    private func run(_ id: SwitchID, fromShortcut: Bool = false, _ action: @escaping @MainActor () async throws -> Void) {
        Task {
            do {
                try await action()
                if fromShortcut { showHUD(id) }
            } catch let error as SwitchError {
                await handle(error, id, fromShortcut, retry: action)
            } catch {
                report(error.localizedDescription, id, fromShortcut)
            }
        }
    }

    private func handle(_ error: SwitchError, _ id: SwitchID, _ fromShortcut: Bool, retry: @escaping @MainActor () async throws -> Void) async {
        switch error {
        case .cancelled: break
        case .configurationRequired: showPreferences(.customize, selecting: id)
        case .verificationFailed: report(tr("error.verification"), id, fromShortcut)
        case .failed(let key, let detail):
            report([tr(key), detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " "), id, fromShortcut)
        case .permissionRequired(.helper):
            if await installHelper() { run(id, fromShortcut: fromShortcut, retry) }
        case .permissionRequired(.bluetooth): permissions.requestBluetooth()
        case .permissionRequired(.automation(let bundleID)):
            let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.deletingPathExtension().lastPathComponent ?? bundleID
            if await dialogs.confirm(title: tr("permission.automation.title", app), message: tr("permission.automation.message", app),
                                     button: tr("permission.open")) { permissions.openAutomationSettings() }
        case .permissionRequired(.inputControl): await requestInputControl()
        }
    }

    func requestInputControl() async {
        permissions.refresh()
        let name = PermissionCenter.inputControlName
        let steps = switch (PermissionCenter.usesOverridePane, permissions.inputControl) {
        case (true, .chosenAppsOnly): tr("permission.input.stepsLimited", name)
        case (true, _): tr("permission.input.stepsOverride", name)
        case (false, _): tr("permission.input.steps", name)
        }
        if await dialogs.confirm(title: tr("permission.input.title", name), message: tr("permission.input.why") + "\n\n" + steps,
                                 button: tr("permission.open")) { permissions.requestInputControl() }
    }

    /// Explains the password prompt before macOS shows it.
    func installHelper() async -> Bool {
        let isUpdate = await helper.status() == .outdated
        guard await dialogs.confirm(title: tr(isUpdate ? "helper.update.title" : "helper.install.title"),
                                    message: tr(isUpdate ? "helper.update.message" : "helper.install.message"),
                                    button: tr("helper.install.button")) else { return false }
        do {
            try await helper.install()
            return true
        } catch SwitchError.cancelled {
            return false
        } catch SwitchError.failed(let key, let detail) {
            dialogs.show(title: tr(key), message: detail ?? "")
        } catch {
            dialogs.show(title: tr("error.helperInstall"), message: error.localizedDescription)
        }
        return false
    }

    private func report(_ message: String, _ id: SwitchID, _ fromShortcut: Bool) {
        if fromShortcut, let descriptor = store.registry[id]?.descriptor {
            hud.show(symbol: "exclamationmark.triangle.fill", title: title(descriptor), detail: message)
        }
        messages[id] = message
        Task {
            try? await Task.sleep(for: .seconds(6))
            if messages[id] == message { messages[id] = nil }
        }
    }

    private func showHUD(_ id: SwitchID) {
        // The black screen or the banner is feedback enough.
        guard ![.screenClean, .lockKeyboard].contains(id), let descriptor = store.registry[id]?.descriptor else { return }
        let snapshot = store.snapshots[id]
        let isOn = descriptor.kind == .action ? nil : snapshot?.isOn
        hud.show(symbol: descriptor.symbol, title: snapshot?.title ?? title(descriptor), detail: tr(isOn.map { $0 ? "state.on" : "state.off" } ?? "state.done"))
    }

    // MARK: Shortcuts

    /// Returns why the shortcut cannot be used, or `nil` when it is set.
    func setShortcut(_ combo: KeyCombo?, for id: SwitchID) -> String? {
        guard let combo else {
            hotKeys.unregister(id)
            preferences.setShortcut(nil, for: id)
            return nil
        }
        if let owner = preferences.owner(of: combo), owner != id, let descriptor = store.registry[owner]?.descriptor {
            return tr("shortcut.usedBy", title(descriptor))
        }
        if HotKeyCenter.isUsedBySystem(combo) { return tr("shortcut.usedBySystem") }
        guard hotKeys.register(combo, for: id) else {
            // Keep the old shortcut working.
            if let old = preferences.shortcuts[id] { _ = hotKeys.register(old, for: id) }
            return tr("shortcut.unavailable")
        }
        preferences.setShortcut(combo, for: id)
        return nil
    }

    // MARK: App

    func showPreferences(_ tab: PreferencesTab, selecting id: SwitchID? = nil) {
        if let id { selectedSwitch = id }
        closePanel()
        preferencesWindow.show(tab)
    }

    func applyAppearance() {
        NSApp.appearance = switch preferences.appearance {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    func setLanguage(_ language: AppLanguage) {
        preferences.language = language
        L10n.shared.use(language)
        // Subtitles were made in the old language.
        for descriptor in store.visibleSwitches { Task { await store.refresh(descriptor.id) } }
    }

    var startsAtLogin: Bool { SMAppService.mainApp.status == .enabled }

    func setStartsAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            dialogs.show(title: tr("general.login.error"), message: error.localizedDescription)
        }
    }
}

enum Links {
    static let repository = URL(string: "https://github.com/dbarobin/sneck")!
    static let issues = repository.appending(path: "issues")
    static let sponsors = URL(string: "https://github.com/sponsors/dbarobin")!
    static let donation = URL(string: "https://ko-fi.com/robinwen")!
    static let license = repository.appending(path: "blob/main/LICENSE")
    static let latestRelease = URL(string: "https://api.github.com/repos/dbarobin/sneck/releases/latest")!
}
