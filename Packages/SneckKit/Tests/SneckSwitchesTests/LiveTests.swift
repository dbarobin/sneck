import CoreGraphics
import Foundation
import SneckCore
import Testing
@testable import SneckSwitches
@testable import SneckSystem

/// Changes real settings for about a second each and puts them back. Skipped unless asked for:
///   SNECK_LIVE_TESTS=1 swift test --filter LiveTests
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["SNECK_LIVE_TESTS"] == "1"))
struct LiveTests {
    private var services: Services {
        let fixture = Fixture()
        return Services(settings: fixture.settings, permissions: PermissionCenter(), runner: SystemProcessRunner(), defaults: SystemDefaults(),
                        scripting: FakeScripting(), helper: FakeHelper(), prompts: FakePrompts(), lockPresenter: FakePresenter())
    }

    /// Windows on screen by owner and layer, which is how the desktop shows whether it reacted.
    private func windows() -> [String: Int] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return Dictionary(list.map { ("\($0["kCGWindowOwnerName"] ?? "") \($0["kCGWindowLayer"] ?? "")", 1) }, uniquingKeysWith: +)
    }

    @Test(arguments: ["reverseScrolling", "nightShift", "trueTone", "hideDock", "hideMenuBar", "hideDesktopIcons", "hideWidgets"])
    func flipAndRestore(id: String) async throws {
        let store = SwitchStore(registry: .standard(services), preferences: AppPreferences(defaults: scratchDefaults()))
        let switchID = SwitchID(rawValue: id)
        let first = try #require(await store.refresh(switchID))
        guard first.availability == .available else { return print("LIVE \(id): unavailable") }
        let original = try #require(first.isOn), before = windows()

        var failure: (any Error)?
        do { try await store.perform(.set(!original), on: switchID) } catch { failure = error }
        try? await Task.sleep(for: .milliseconds(900))
        let changed = await store.refresh(switchID)?.isOn, during = windows()
        do { try await store.perform(.set(original), on: switchID) } catch { failure = failure ?? error }
        try? await Task.sleep(for: .milliseconds(500))

        let difference = Set(before.keys).union(during.keys).filter { before[$0] != during[$0] }.sorted()
        print("LIVE \(id): \(original) -> \(String(describing: changed)) -> \(String(describing: await store.refresh(switchID)?.isOn)), windows changed: \(difference)")
        #expect(failure == nil)
        #expect(changed == !original)
        #expect(await store.refresh(switchID)?.isOn == original)
    }

    @Test func keepAwakeIsVisibleToMacOS() async throws {
        let assertion = PowerAssertion()
        try assertion.start(allowDisplaySleep: false)
        #expect(try await SystemProcessRunner().check("/usr/bin/pmset", ["-g", "assertions"]).contains("Sneck: Keep Awake"))
        assertion.stop()
        #expect(try await !SystemProcessRunner().check("/usr/bin/pmset", ["-g", "assertions"]).contains("Sneck: Keep Awake"))
    }

    /// Reads only.
    @Test func readOnly() async throws {
        let store = SwitchStore(registry: .standard(services), preferences: AppPreferences(defaults: scratchDefaults()))
        for id in ["darkMode", "stageManager", "showHiddenFiles", "resolution", "lowPower", "energyMode", "charging", "muteMicrophone", "ejectDisk"] {
            let snapshot = try #require(await store.refresh(SwitchID(rawValue: id)))
            print("LIVE \(id): on=\(String(describing: snapshot.isOn)) \(snapshot.availability) options=\(snapshot.options.count)")
        }
    }
}
