import Foundation
import SneckCore
import SneckSystem

@MainActor
final class KeepAwakeSwitch: SwitchItem {
    static let durations = [0, 15 * 60, 60 * 60, 3 * 60 * 60]

    let descriptor: SwitchDescriptor
    let visiblePollInterval: Duration? = .seconds(10)
    private let settings: SwitchSettings
    private let assertion: any WakeKeeping
    private let helper: any PowerHelping
    private let battery: @MainActor () -> Battery?
    private let now: @MainActor () -> Date
    private var deadline: Date?
    private var lidHeld = false
    private var watch: Task<Void, Never>?
    private var onChange: (@MainActor () -> Void)?

    init(_ descriptor: SwitchDescriptor, settings: SwitchSettings, helper: any PowerHelping,
         assertion: any WakeKeeping = PowerAssertion(), battery: @escaping @MainActor () -> Battery? = Battery.current,
         now: @escaping @MainActor () -> Date = { .now }) {
        self.descriptor = descriptor
        self.settings = settings
        self.helper = helper
        self.assertion = assertion
        self.battery = battery
        self.now = now
    }

    func snapshot() async -> SwitchSnapshot {
        await enforceLimits()
        let durations = Self.durations.map {
            SwitchOption(id: String($0), title: Self.title($0), isSelected: $0 == settings.keepAwakeDuration)
        }
        var options = durations
        if battery() != nil {
            options.append(SwitchOption(id: "lid", title: tr("keepAwake.lid"), isSelected: isLidSelected, separated: true))
        }
        return SwitchSnapshot(isOn: assertion.isActive, subtitle: subtitle, options: options)
    }

    /// During a session, whether the lid option is really in effect. After an update of Sneck it
    /// is not until the helper has been updated too.
    private var isLidSelected: Bool { settings.keepAwakeWithLidClosed && (lidHeld || !assertion.isActive) }

    private var subtitle: String {
        guard assertion.isActive else { return tr("keepAwake.off", Self.title(settings.keepAwakeDuration)) }
        var text = tr("keepAwake.indefinitely")
        if let deadline {
            let minutes = max(1, Int((deadline.timeIntervalSince(now()) / 60).rounded(.up)))
            text = minutes >= 60 ? tr("keepAwake.leftHours", minutes / 60, minutes % 60) : tr("keepAwake.leftMinutes", minutes)
        }
        return lidHeld ? text + " · " + tr("keepAwake.lidShort") : text
    }

    static func title(_ seconds: Int) -> String {
        switch seconds {
        case 0: tr("duration.indefinitely")
        case ..<3600: tr("duration.minutes", seconds / 60)
        default: tr("duration.hours", seconds / 3600)
        }
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }

    func perform(_ intent: SwitchIntent) async throws {
        switch intent {
        case .set(true), .trigger: try await start()
        case .set(false): await stop()
        case .select("lid"):
            if isLidSelected {
                settings.keepAwakeWithLidClosed = false
                if lidHeld { await releaseLid() }
            } else {
                // Only remember the choice once the helper is there to honour it.
                if assertion.isActive { try await holdLid() }
                settings.keepAwakeWithLidClosed = true
                if !assertion.isActive { try await start() }
            }
        case .select(let id):
            guard let seconds = Int(id), Self.durations.contains(seconds) else { return }
            settings.keepAwakeDuration = seconds
            try await start()
        }
    }

    private func start() async throws {
        try assertion.start(allowDisplaySleep: settings.keepAwakeAllowsDisplaySleep)
        deadline = settings.keepAwakeDuration > 0 ? now().addingTimeInterval(TimeInterval(settings.keepAwakeDuration)) : nil
        settings.keepAwakeUntil = deadline ?? .distantFuture
        startWatch()
        guard settings.keepAwakeWithLidClosed, !lidHeld else { return }
        do {
            try await holdLid()
        } catch {
            // Without its helper the option cannot work, so do not pretend it does.
            settings.keepAwakeWithLidClosed = false
            throw error
        }
    }

    /// Continues the session that was running when Sneck last quit, up to its original end.
    func restore() async {
        guard let until = settings.keepAwakeUntil, !assertion.isActive else { return }
        guard until > now(), (try? assertion.start(allowDisplaySleep: settings.keepAwakeAllowsDisplaySleep)) != nil else {
            settings.keepAwakeUntil = nil
            return
        }
        deadline = until == .distantFuture ? nil : until
        startWatch()
        // Never asks for a password at launch: without the helper, only the lid option is left out.
        if settings.keepAwakeWithLidClosed { try? await holdLid() }
    }

    private func holdLid() async throws {
        try await helper.setSleepDisabled(true)
        lidHeld = true
        startWatch()
    }

    private func releaseLid() async {
        try? await helper.setSleepDisabled(false)
        lidHeld = false
    }

    private func stop() async {
        watch?.cancel()
        watch = nil
        deadline = nil
        settings.keepAwakeUntil = nil
        assertion.stop()
        if lidHeld { await releaseLid() }
    }

    /// Runs only while there is a deadline or a battery level to watch.
    private func startWatch() {
        watch?.cancel()
        watch = nil
        guard deadline != nil || lidHeld else { return }
        watch = Task { [weak self] in
            while !Task.isCancelled {
                let wait = min(30, max(1, self?.deadline?.timeIntervalSince(.now) ?? 30))
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled, let self else { return }
                if await enforceLimits() {
                    onChange?()
                    return
                }
            }
        }
    }

    /// Ends the session at its deadline, or when a closed Mac is running its battery down.
    @discardableResult
    func enforceLimits() async -> Bool {
        guard assertion.isActive else { return false }
        let expired = deadline.map { $0 <= now() } ?? false
        let low = lidHeld && (battery().map { $0.isDischarging && $0.percent <= settings.keepAwakeBatteryFloor } ?? false)
        guard expired || low else { return false }
        await stop()
        return true
    }
}
