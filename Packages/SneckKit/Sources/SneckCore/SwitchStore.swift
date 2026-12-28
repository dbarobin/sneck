import Foundation
import Observation

/// Owns the live switches and the state the interface shows.
@MainActor @Observable
public final class SwitchStore {
    public private(set) var snapshots: [SwitchID: SwitchSnapshot] = [:]
    public private(set) var busy: Set<SwitchID> = []
    /// Actions that have just succeeded. Most finish at once, so without this a click seems to do nothing.
    public private(set) var finished: Set<SwitchID> = []

    @ObservationIgnored public let registry: SwitchRegistry
    @ObservationIgnored public let preferences: AppPreferences
    @ObservationIgnored private var live: [SwitchID: any SwitchItem] = [:]
    @ObservationIgnored private var generation: [SwitchID: Int] = [:]
    @ObservationIgnored private var finishedTimers: [SwitchID: Task<Void, Never>] = [:]
    @ObservationIgnored private let finishedDuration: Duration
    @ObservationIgnored private var pollers: [Task<Void, Never>] = []
    /// Long enough for macOS to report a change it has just accepted.
    @ObservationIgnored private let settleDelays: [Duration]

    public init(registry: SwitchRegistry, preferences: AppPreferences,
                settleDelays: [Duration] = [.milliseconds(80), .milliseconds(250), .milliseconds(700), .seconds(1)],
                finishedDuration: Duration = .milliseconds(900)) {
        self.registry = registry
        self.preferences = preferences
        self.settleDelays = settleDelays
        self.finishedDuration = finishedDuration
        preferences.adopt(registry.descriptors)
    }

    public var visibleSwitches: [SwitchDescriptor] {
        preferences.order.filter(preferences.enabled.contains).compactMap { registry[$0]?.descriptor }
    }

    public var allSwitches: [SwitchDescriptor] {
        preferences.order.compactMap { registry[$0]?.descriptor }
    }

    private func item(_ id: SwitchID) -> (any SwitchItem)? {
        if let item = live[id] { return item }
        guard let item = registry[id]?.make() else { return nil }
        live[id] = item
        item.startObserving { [weak self] in
            Task { await self?.refresh(id) }
        }
        return item
    }

    public func restore(_ id: SwitchID) async {
        await item(id)?.restore()
        await refresh(id)
    }

    @discardableResult
    public func refresh(_ id: SwitchID) async -> SwitchSnapshot? {
        guard let item = item(id) else { return nil }
        let current = (generation[id] ?? 0) + 1
        generation[id] = current
        let snapshot = await item.snapshot()
        // A slower, older read must not overwrite a newer one.
        if generation[id] == current, snapshots[id] != snapshot { snapshots[id] = snapshot }
        return snapshot
    }

    public func panelDidOpen() {
        panelDidClose()
        for id in visibleSwitches.map(\.id) {
            Task { await refresh(id) }
            guard let interval = item(id)?.visiblePollInterval else { continue }
            pollers.append(Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: interval)
                    guard !Task.isCancelled else { return }
                    await self?.refresh(id)
                }
            })
        }
    }

    public func panelDidClose() {
        pollers.forEach { $0.cancel() }
        pollers = []
    }

    /// What clicking the row's switch, or pressing its shortcut, does.
    public func activate(_ id: SwitchID) async throws {
        guard let descriptor = registry[id]?.descriptor else { return }
        if descriptor.kind == .action { return try await perform(.trigger, on: id) }
        // Read first: a shortcut may be pressed when the last snapshot is stale.
        guard let snapshot = await refresh(id) else { return }
        if let isOn = snapshot.isOn {
            try await perform(.set(!isOn), on: id)
        } else {
            try await perform(.trigger, on: id)
        }
    }

    public func perform(_ intent: SwitchIntent, on id: SwitchID) async throws {
        guard let item = item(id), busy.insert(id).inserted else { return }
        defer { busy.remove(id) }

        if case .unsupported(let reason) = snapshots[id]?.availability {
            throw SwitchError.failed(messageKey: reason)
        }
        do {
            try await item.perform(intent)
        } catch {
            await refresh(id)
            throw error
        }
        try await verify(intent, id)
        preferences.usageCount += 1
        if intent == .trigger { showFinished(id) }
    }

    private func showFinished(_ id: SwitchID) {
        finished.insert(id)
        finishedTimers[id]?.cancel()
        finishedTimers[id] = Task {
            try? await Task.sleep(for: finishedDuration)
            if !Task.isCancelled { finished.remove(id) }
        }
    }

    private func verify(_ intent: SwitchIntent, _ id: SwitchID) async throws {
        let snapshot = await refresh(id)
        guard case .set(let wanted) = intent, let isOn = snapshot?.isOn, isOn != wanted else { return }
        for delay in settleDelays {
            try? await Task.sleep(for: delay)
            guard let isOn = await refresh(id)?.isOn else { return }
            if isOn == wanted { return }
        }
        throw SwitchError.verificationFailed
    }
}
