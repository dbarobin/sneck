import SneckCore
import SneckSystem

/// Questions a switch may ask. The app shows them.
@MainActor
public protocol Prompting: AnyObject {
    /// Answers "no" by itself after `timeout` seconds, if there is one.
    func confirm(title: String, message: String, button: String, timeout: Int?) async -> Bool
}

/// What is on screen while input is blocked.
@MainActor
public protocol InputLockPresenting: AnyObject {
    func show(_ scope: InputBlocker.Scope, onUnlock: @escaping @MainActor () -> Void)
    func update(holdProgress: Double)
    func hide()
}

/// What the switches need from outside. Tests pass their own.
@MainActor
public struct Services {
    public let settings: SwitchSettings
    public let permissions: PermissionCenter
    public let runner: any ProcessRunning
    public let defaults: any DefaultsStoring
    public let scripting: any Scripting
    public let helper: any PowerHelping
    public let prompts: any Prompting
    public let lockPresenter: any InputLockPresenting

    public init(settings: SwitchSettings, permissions: PermissionCenter, runner: any ProcessRunning,
                defaults: any DefaultsStoring, scripting: any Scripting, helper: any PowerHelping,
                prompts: any Prompting, lockPresenter: any InputLockPresenting) {
        self.settings = settings
        self.permissions = permissions
        self.runner = runner
        self.defaults = defaults
        self.scripting = scripting
        self.helper = helper
        self.prompts = prompts
        self.lockPresenter = lockPresenter
    }
}
