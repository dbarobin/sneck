import Foundation
import SneckCore
import SneckHelperProtocol
import SneckSystem

/// Low Power Mode and Energy Mode are two views of one macOS setting.
@MainActor
final class PowerModeService {
    private let runner: any ProcessRunning
    private let helper: any PowerHelping
    private let battery: @MainActor () -> Battery?
    private var capabilities: String?

    init(runner: any ProcessRunning, helper: any PowerHelping, battery: @escaping @MainActor () -> Battery? = Battery.current) {
        self.runner = runner
        self.helper = helper
        self.battery = battery
    }

    func read() async -> (mode: PowerMode, supported: [PowerMode])? {
        guard let custom = try? await runner.check(Pmset.path, ["-g", "custom"]) else { return nil }
        if capabilities == nil { capabilities = try? await runner.check(Pmset.path, ["-g", "cap"]) }
        let supported = Pmset.supportedModes(capabilities: capabilities ?? "", customOutput: custom)
        guard !supported.isEmpty,
              let mode = Pmset.mode(customOutput: custom, onBattery: battery()?.isDischarging ?? false) else { return nil }
        return (mode, supported)
    }

    func set(_ mode: PowerMode) async throws { try await helper.setPowerMode(mode) }

    static let observer: BasicSwitch.Observer = { onChange in
        NotificationCenter.default.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated(onChange)
        }
    }
}

@MainActor
enum PowerModeSwitches {
    static func lowPower(_ descriptor: SwitchDescriptor, _ service: PowerModeService) -> BasicSwitch {
        BasicSwitch(descriptor, observe: PowerModeService.observer, read: {
            guard let state = await service.read() else { return .unsupported("unsupported.lowPower") }
            return SwitchSnapshot(isOn: state.mode == .low)
        }, write: { on in
            try await service.set(on ? .low : .automatic)
        })
    }
}

/// On means anything but Automatic. Turning it on picks High Power, the reason to have this switch
/// next to Low Power Mode; the menu offers every mode.
@MainActor
final class EnergyModeSwitch: SwitchItem {
    let descriptor: SwitchDescriptor
    let visiblePollInterval: Duration? = .seconds(3)
    private let service: PowerModeService

    init(_ descriptor: SwitchDescriptor, _ service: PowerModeService) {
        self.descriptor = descriptor
        self.service = service
    }

    static func title(_ mode: PowerMode) -> String {
        switch mode {
        case .automatic: tr("energy.automatic")
        case .low: tr("energy.low")
        case .high: tr("energy.high")
        }
    }

    func snapshot() async -> SwitchSnapshot {
        guard let state = await service.read(), state.supported.contains(.high) else { return .unsupported("unsupported.energyMode") }
        return SwitchSnapshot(isOn: state.mode != .automatic, subtitle: Self.title(state.mode), options: state.supported.map {
            SwitchOption(id: String($0.rawValue), title: Self.title($0), isSelected: $0 == state.mode)
        })
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) { PowerModeService.observer(onChange) }

    func perform(_ intent: SwitchIntent) async throws {
        switch intent {
        case .set(let on): try await service.set(on ? .high : .automatic)
        case .trigger: try await service.set(.high)
        case .select(let id):
            guard let mode = Int(id).flatMap(PowerMode.init) else { return }
            try await service.set(mode)
        }
    }
}

@MainActor
final class ChargingSwitch: SwitchItem {
    let descriptor: SwitchDescriptor
    let visiblePollInterval: Duration? = .seconds(5)
    private let settings: SwitchSettings
    private let limiter: any ChargeLimiting
    private let battery: @MainActor () -> Battery?

    init(_ descriptor: SwitchDescriptor, settings: SwitchSettings, limiter: any ChargeLimiting = SystemChargeLimit(),
         battery: @escaping @MainActor () -> Battery? = Battery.current) {
        self.descriptor = descriptor
        self.settings = settings
        self.limiter = limiter
        self.battery = battery
    }

    func snapshot() async -> SwitchSnapshot {
        guard battery() != nil else { return .unsupported("unsupported.battery") }
        let limiter = limiter
        let state = await offMain { () -> (Int, [Int])? in
            guard limiter.isSupported, let current = limiter.current() else { return nil }
            return (current, limiter.choices())
        }
        guard let (current, choices) = state, !choices.isEmpty else { return .unsupported("unsupported.chargeLimit") }
        // Follow a limit chosen in System Settings, so turning the switch off and on keeps it.
        if current > 0, choices.contains(current), settings.chargeLimit != current { settings.chargeLimit = current }
        let shown = current > 0 ? current : settings.chargeLimit
        return SwitchSnapshot(isOn: current > 0, subtitle: tr(current > 0 ? "charging.on" : "charging.off", shown),
                              options: choices.map { SwitchOption(id: String($0), title: "\($0)%", isSelected: $0 == shown) })
    }

    func perform(_ intent: SwitchIntent) async throws {
        let target: Int?
        switch intent {
        case .set(true), .trigger: target = settings.chargeLimit
        case .set(false): target = nil
        case .select(let id):
            guard let percent = Int(id) else { return }
            target = percent
        }
        let limiter = limiter
        guard await offMain({ limiter.set(target) }) else { throw SwitchError.failed(messageKey: "error.system") }
        if let target { settings.chargeLimit = target }
    }
}
