import Foundation
import SneckCore
import SneckSystem

/// Screen Clean and Lock Keyboard. Only one can be active, since both take over the keyboard.
@MainActor
final class InputLockSwitch: SwitchItem {
    private static weak var active: InputLockSwitch?

    let descriptor: SwitchDescriptor
    private let scope: InputBlocker.Scope
    private let services: Services
    private let blocker = InputBlocker()
    private var isActive = false
    private var limit: Task<Void, Never>?
    private var onChange: (@MainActor () -> Void)?

    init(_ descriptor: SwitchDescriptor, _ scope: InputBlocker.Scope, _ services: Services) {
        self.descriptor = descriptor
        self.scope = scope
        self.services = services
        blocker.onHoldProgress = { [weak self] in self?.services.lockPresenter.update(holdProgress: $0) }
        blocker.onEscape = { [weak self] in self?.stop() }
    }

    func snapshot() async -> SwitchSnapshot { SwitchSnapshot(isOn: isActive) }
    func startObserving(_ onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }

    func perform(_ intent: SwitchIntent) async throws {
        if intent == .set(false) { return stop() }
        services.permissions.refresh()
        guard services.permissions.inputControl == .granted else { throw SwitchError.permissionRequired(.inputControl) }
        Self.active?.stop()
        // Start blocking first: a black screen that does not block input would be misleading.
        guard blocker.start(scope) else { throw SwitchError.permissionRequired(.inputControl) }
        isActive = true
        Self.active = self
        services.lockPresenter.show(scope) { [weak self] in self?.stop() }
        let minutes = services.settings.inputLockLimit
        guard minutes > 0 else { return }
        limit = Task { [weak self] in
            try? await Task.sleep(for: .seconds(minutes * 60))
            if !Task.isCancelled { self?.stop() }
        }
    }

    private func stop() {
        guard isActive else { return }
        isActive = false
        limit?.cancel()
        limit = nil
        blocker.stop()
        services.lockPresenter.hide()
        onChange?()
    }
}
