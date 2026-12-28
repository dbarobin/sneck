import Foundation
import Testing
@testable import SneckCore

@MainActor
final class FakeSwitch: SwitchItem {
    let descriptor: SwitchDescriptor
    var state: SwitchSnapshot
    var accepts = true
    var error: SwitchError?
    var received: [SwitchIntent] = []
    var onChange: (@MainActor () -> Void)?

    init(_ descriptor: SwitchDescriptor, _ state: SwitchSnapshot = SwitchSnapshot()) {
        self.descriptor = descriptor
        self.state = state
    }

    func snapshot() async -> SwitchSnapshot { state }
    func startObserving(_ onChange: @escaping @MainActor () -> Void) { self.onChange = onChange }
    func perform(_ intent: SwitchIntent) async throws {
        received.append(intent)
        if let error { throw error }
        if accepts, case .set(let on) = intent { state.isOn = on }
    }
}

@MainActor
func scratchDefaults() -> UserDefaults {
    let name = "SneckTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}

@MainActor
struct StoreTests {
    let toggle = FakeSwitch(SwitchDescriptor("a", .power, symbol: "", enabledByDefault: true))
    let action = FakeSwitch(SwitchDescriptor("b", .maintenance, .action, symbol: ""))
    let preferences = AppPreferences(defaults: scratchDefaults())
    let store: SwitchStore

    init() {
        var registry = SwitchRegistry()
        let toggle = toggle, action = action
        registry.register(toggle.descriptor) { _ in toggle }
        registry.register(action.descriptor) { _ in action }
        store = SwitchStore(registry: registry, preferences: preferences, settleDelays: [.milliseconds(1)], finishedDuration: .milliseconds(50))
    }

    @Test func activatingFlipsTheStateTheSystemReports() async throws {
        toggle.state.isOn = true
        try await store.activate("a")
        #expect(toggle.received == [.set(false)])
        #expect(store.snapshots["a"]?.isOn == false)
        #expect(preferences.usageCount == 1)
    }

    @Test func aFinishedActionIsShownBriefly() async throws {
        try await store.activate("b")
        #expect(store.finished == ["b"])
        for _ in 0..<100 where !store.finished.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(store.finished.isEmpty)
        try await store.activate("a")
        #expect(store.finished.isEmpty)
    }

    @Test func aChangeTheSystemIgnoresIsAnErrorAndNotCounted() async {
        toggle.accepts = false
        await #expect(throws: SwitchError.verificationFailed) { try await store.activate("a") }
        #expect(store.snapshots["a"]?.isOn == false)
        #expect(preferences.usageCount == 0)
    }

    @Test func failuresAreNotCounted() async {
        action.error = .cancelled
        await #expect(throws: SwitchError.cancelled) { try await store.activate("b") }
        #expect(preferences.usageCount == 0)
        #expect(store.busy.isEmpty)
    }

    @Test func anUnreadableStateTriggersInsteadOfGuessing() async throws {
        toggle.state.isOn = nil
        try await store.activate("a")
        #expect(toggle.received == [.trigger])
    }

    @Test func unsupportedSwitchesAreNeverRun() async {
        toggle.state = .unsupported("reason")
        await #expect(throws: SwitchError.failed(messageKey: "reason")) { try await store.activate("a") }
        #expect(toggle.received.isEmpty)
    }

    @Test func outsideChangesReachTheSnapshot() async throws {
        await store.refresh("a")
        toggle.state.isOn = true
        toggle.onChange?()
        for _ in 0..<100 where store.snapshots["a"]?.isOn != true { try await Task.sleep(for: .milliseconds(5)) }
        #expect(store.snapshots["a"]?.isOn == true)
    }

    @Test func onlyEnabledSwitchesAreVisible() {
        #expect(store.visibleSwitches.map(\.id) == ["a"])
        preferences.setEnabled("b", true)
        preferences.move(from: [1], to: 0)
        #expect(store.visibleSwitches.map(\.id) == ["b", "a"])
    }
}

@MainActor
struct PreferencesTests {
    private func descriptor(_ id: String, _ enabled: Bool = false) -> SwitchDescriptor {
        SwitchDescriptor(SwitchID(rawValue: id), .power, symbol: "", enabledByDefault: enabled)
    }

    @Test func newVersionsKeepTheUsersOrderAndChoices() {
        let defaults = scratchDefaults()
        let first = AppPreferences(defaults: defaults)
        first.adopt([descriptor("a", true), descriptor("b"), descriptor("gone", true)])
        first.move(from: [1], to: 0)
        first.setEnabled("a", false)

        let second = AppPreferences(defaults: defaults)
        second.adopt([descriptor("a", true), descriptor("b"), descriptor("new", true)])
        #expect(second.order == ["b", "a", "new"])
        #expect(second.enabled == ["new"])
    }

    @Test func moving() {
        let cases: [(source: IndexSet, destination: Int, expected: String)] =
            [([0], 3, "bcad"), ([3], 0, "dabc"), ([0, 2], 4, "bdac"), ([1], 1, "abcd")]
        for (source, destination, expected) in cases {
            let preferences = AppPreferences(defaults: scratchDefaults())
            preferences.adopt(["a", "b", "c", "d"].map { descriptor($0) })
            preferences.move(from: source, to: destination)
            #expect(preferences.order.map(\.rawValue).joined() == expected)
        }
    }

    @Test func shortcutsPersistAndFindTheirOwner() {
        let defaults = scratchDefaults(), combo = KeyCombo(keyCode: 3, modifiers: 256)
        AppPreferences(defaults: defaults).setShortcut(combo, for: "a")
        let reloaded = AppPreferences(defaults: defaults)
        #expect(reloaded.owner(of: combo) == "a")
        reloaded.setShortcut(nil, for: "a")
        #expect(AppPreferences(defaults: defaults).shortcuts.isEmpty)
    }
}

struct VersionTests {
    @Test func ordering() throws {
        let sorted = ["0.1.0-beta.2", "0.1.0-beta.10", "v0.1.0", "0.1.1", "0.2", "0.10.0", "1.0.0"]
        let versions = try sorted.map { try #require(Version($0)) }
        #expect(versions == versions.shuffled().sorted())
        #expect(Version("1.0") == Version("1.0.0"))
        #expect(Version("latest") == nil)
        #expect(Version("1..0") == nil)
    }
}
