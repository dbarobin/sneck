import Foundation
import SneckCore
import SneckSystem

@MainActor
final class HeadphonesSwitch: SwitchItem {
    let descriptor: SwitchDescriptor
    let visiblePollInterval: Duration? = .seconds(3)
    private let settings: SwitchSettings
    private let isAllowed: @MainActor () -> Bool
    private let makeController: @MainActor () -> any HeadphonesControlling
    private var controller: (any HeadphonesControlling)?
    private var onChange: (@MainActor () -> Void)?

    init(_ descriptor: SwitchDescriptor, settings: SwitchSettings, isAllowed: @escaping @MainActor () -> Bool,
         controller: @escaping @MainActor () -> any HeadphonesControlling = { SystemHeadphones() }) {
        self.descriptor = descriptor
        self.settings = settings
        self.isAllowed = isAllowed
        makeController = controller
    }

    /// Touching Bluetooth makes macOS ask for access, so wait until the user has asked for it.
    private func allowedController() -> (any HeadphonesControlling)? {
        guard isAllowed() else { return nil }
        if let controller { return controller }
        let new = makeController()
        new.observe { [weak self] in self?.onChange?() }
        controller = new
        return new
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }

    func snapshot() async -> SwitchSnapshot {
        guard let address = settings.headphonesAddress else { return SwitchSnapshot(subtitle: tr("headphones.none")) }
        return SwitchSnapshot(isOn: allowedController()?.isConnected(address) ?? false, title: settings.headphonesName)
    }

    func perform(_ intent: SwitchIntent) async throws {
        guard let controller = allowedController() else { throw SwitchError.permissionRequired(.bluetooth) }
        guard let address = settings.headphonesAddress else { throw SwitchError.configurationRequired }
        if intent == .set(false) { return try await controller.disconnect(address) }
        try await controller.connect(address)
        if settings.headphonesTakeOutput { Task { await controller.useAsOutput(address) } }
    }
}
