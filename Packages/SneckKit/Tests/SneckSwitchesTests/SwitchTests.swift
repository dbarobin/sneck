import AppKit
import Foundation
import SneckCore
import SneckHelperProtocol
import Testing
@testable import SneckSwitches
@testable import SneckSystem

// MARK: Stand-ins. No test touches the real system.

final class Shared<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value
    init(_ value: Value) { stored = value }
    var value: Value {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}

struct FakeRunner: ProcessRunning {
    let calls = Shared<[[String]]>([])
    var respond: @Sendable ([String]) -> ProcessResult = { _ in ProcessResult(status: 0, output: "") }
    func run(_ path: String, _ arguments: [String]) async throws -> ProcessResult {
        calls.value.append([path] + arguments)
        return respond(arguments)
    }
}

struct FakeDefaults: DefaultsStoring {
    let values = Shared<[String: Any]>([:])
    func bool(_ key: String, _ domain: String) -> Bool? { values.value["\(domain)/\(key)"] as? Bool }
    func string(_ key: String, _ domain: String) -> String? { values.value["\(domain)/\(key)"] as? String }
    func set(_ value: Bool, _ key: String, _ domain: String) { values.value["\(domain)/\(key)"] = value }
}

struct FakeScripting: Scripting {
    let scripts = Shared<[String]>([])
    var allowed = true
    var respond: @Sendable (String) -> String = { _ in "" }
    func isAllowed(_ bundleID: String) async -> Bool { allowed }
    func run(_ source: String, controlling bundleID: String) async throws -> String {
        scripts.value.append(source)
        return respond(source)
    }
}

@MainActor
final class FakeHelper: PowerHelping {
    var error: SwitchError?
    var modes: [PowerMode] = []
    var sleepDisabled = false
    func setPowerMode(_ mode: PowerMode) async throws {
        if let error { throw error }
        modes.append(mode)
    }
    func setSleepDisabled(_ disabled: Bool) async throws {
        if let error { throw error }
        sleepDisabled = disabled
    }
}

@MainActor
final class FakePrompts: Prompting {
    var answer = true
    var asked = 0
    func confirm(title: String, message: String, button: String, timeout: Int?) async -> Bool {
        asked += 1
        return answer
    }
}

@MainActor
final class FakePresenter: InputLockPresenting {
    func show(_ scope: InputBlocker.Scope, onUnlock: @escaping @MainActor () -> Void) {}
    func update(holdProgress: Double) {}
    func hide() {}
}

@MainActor
func scratchDefaults() -> UserDefaults { UserDefaults(suiteName: "SneckTests.\(UUID().uuidString)")! }

@MainActor
struct Fixture {
    let settings = SwitchSettings(defaults: scratchDefaults())
    let helper = FakeHelper()
    let prompts = FakePrompts()
    let defaults = FakeDefaults()
    var runner = FakeRunner()
    var scripting = FakeScripting()
    var services: Services {
        Services(settings: settings, permissions: PermissionCenter(), runner: runner, defaults: defaults, scripting: scripting,
                 helper: helper, prompts: prompts, lockPresenter: FakePresenter())
    }
}

let toggleDescriptor = SwitchDescriptor("test", .power, symbol: "")

// MARK: Tests

@MainActor
struct CatalogTests {
    @Test func hasAll29SwitchesInTheirCategories() {
        let all = SwitchRegistry.standard(Fixture().services).descriptors
        #expect(all.count == 29)
        #expect(Set(all.map(\.id)).count == 29)
        let counts = Dictionary(grouping: all, by: \.category).mapValues(\.count)
        #expect(counts == [.appearance: 8, .power: 9, .devices: 5, .maintenance: 7])
    }

    /// A symbol newer than the deployment target would be blank on macOS 14.
    @Test func everySymbolExistsOnMacOS14() throws {
        let url = URL(filePath: "/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist")
        let plist = try #require(PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        let years = try #require(plist["symbols"] as? [String: String])
        let releases = try #require(plist["year_to_release"] as? [String: [String: String]])
        for symbol in SwitchRegistry.standard(Fixture().services).descriptors.map(\.symbol) {
            let release = years[symbol].flatMap { releases[$0]?["macOS"] }.flatMap(Double.init)
            #expect(release.map { $0 <= 14 } == true, "\(symbol)")
        }
    }

    @Test func everySwitchHasAnIllustration() {
        var root = URL(filePath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        for id in SwitchRegistry.standard(Fixture().services).descriptors.map(\.id.rawValue) {
            let file = root.appending(path: "App/Resources/Assets.xcassets/Switches/\(id).imageset/\(id).svg")
            #expect(FileManager.default.fileExists(atPath: file.path), "\(id)")
        }
    }

    /// Every key used in the code must exist in both languages.
    @Test func everyStringIsTranslated() throws {
        var root = URL(filePath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let data = try Data(contentsOf: root.appending(path: "App/Resources/Localizable.xcstrings"))
        let catalog = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: [String: Any]])
        let translated = Set(strings.filter { Set(($0.value["localizations"] as? [String: Any] ?? [:]).keys).isSuperset(of: ["en", "zh-Hans"]) }.keys)

        var used = Set(SwitchRegistry.standard(Fixture().services).descriptors.flatMap { [$0.titleKey, $0.infoKey] })
        let patterns = [/tr\("([^"\\]+)"/, /messageKey: "([^"]+)"/, /unsupported(?:: |\()"([^"]+)"/, /\? "([a-zA-Z]+\.[a-zA-Z.]+)" : "[a-zA-Z.]+"/,
                        /\? "[a-zA-Z.]+" : "([a-zA-Z]+\.[a-zA-Z.]+)"/]
        for folder in ["App", "Packages/SneckKit/Sources"] {
            let files = FileManager.default.enumerator(at: root.appending(path: folder), includingPropertiesForKeys: nil)
            while let file = files?.nextObject() as? URL {
                guard file.pathExtension == "swift" else { continue }
                let code = try String(contentsOf: file, encoding: .utf8)
                for pattern in patterns { used.formUnion(code.matches(of: pattern).map { String($0.output.1) }) }
            }
        }
        #expect(used.count > 100)
        #expect(used.subtracting(translated).sorted() == [])
    }
}

@MainActor
struct AppearanceTests {
    @Test func fallsBackToAScriptWhenThePrivateCallIsGone() async throws {
        let fixture = Fixture()
        let missing = SystemToggle(read: { nil }, write: { _ in false })
        let item = AppearanceSwitches.darkMode(toggleDescriptor, fixture.services, missing)
        try await item.perform(.set(true))
        #expect(fixture.scripting.scripts.value == ["tell application \"System Events\" to tell appearance preferences to set dark mode to true"])
    }

    @Test func desktopItemsFollowStageManager() async throws {
        let fixture = Fixture(), domain = "com.apple.WindowManager"
        let item = AppearanceSwitches.desktopItem(toggleDescriptor, fixture.services, standard: "Standard", stage: "Stage")
        try await item.perform(.set(true))
        #expect(fixture.defaults.bool("Standard", domain) == true)
        fixture.defaults.set(true, "GloballyEnabled", domain)
        #expect(await item.snapshot().isOn == false)
        try await item.perform(.set(true))
        #expect(fixture.defaults.bool("Stage", domain) == true)
    }

    final class FakeApp: WindowedApp {
        let bundleIdentifier: String?
        init(_ id: String? = nil) { bundleIdentifier = id }
        var isHidden = false, isTerminated = false, refuses = false
        func hide() -> Bool { if !refuses { isHidden = true }; return !refuses }
        func unhide() -> Bool { isHidden = false; return true }
    }

    @Test func hideWindowsRestoresOnlyWhatItHid() async throws {
        let open = FakeApp(), alreadyHidden = FakeApp(), stubborn = FakeApp()
        alreadyHidden.isHidden = true
        stubborn.refuses = true
        let item = HideWindowsSwitch(toggleDescriptor, settings: Fixture().settings) { [open, alreadyHidden, stubborn] }
        try await item.perform(.set(true))
        #expect(open.isHidden)
        #expect(await item.snapshot().isOn == true)
        try await item.perform(.set(false))
        #expect(!open.isHidden)
        #expect(alreadyHidden.isHidden)
    }

    @Test func hideWindowsIsRememberedAfterARestart() async throws {
        let settings = Fixture().settings, app = FakeApp("a"), alreadyHidden = FakeApp("b")
        alreadyHidden.isHidden = true
        func make() -> HideWindowsSwitch { HideWindowsSwitch(toggleDescriptor, settings: settings) { [app, alreadyHidden] } }
        try await make().perform(.set(true))
        let restarted = make()
        #expect(await restarted.snapshot().isOn == true)
        try await restarted.perform(.set(false))
        #expect(!app.isHidden && alreadyHidden.isHidden)
        #expect(await make().snapshot().isOn == false)
    }

    @Test func reopeningAWindowTurnsHideWindowsOff() async throws {
        let app = FakeApp()
        let item = HideWindowsSwitch(toggleDescriptor, settings: Fixture().settings) { [app] }
        try await item.perform(.set(true))
        app.isHidden = false
        #expect(await item.snapshot().isOn == false)
    }
}

@MainActor
final class FakeAssertion: WakeKeeping {
    var isActive = false
    func start(allowDisplaySleep: Bool) throws { isActive = true }
    func stop() { isActive = false }
}

@MainActor
struct KeepAwakeTests {
    let fixture = Fixture()
    let assertion = FakeAssertion()
    let clock = Shared(Date(timeIntervalSince1970: 0))
    let battery = Shared<Battery?>(Battery(percent: 80, isDischarging: false))

    private func make() -> KeepAwakeSwitch {
        let clock = clock, battery = battery
        return KeepAwakeSwitch(toggleDescriptor, settings: fixture.settings, helper: fixture.helper, assertion: assertion,
                               battery: { battery.value }, now: { clock.value })
    }

    @Test func endsAtItsDeadline() async throws {
        let item = make()
        try await item.perform(.select(optionID: "900"))
        #expect(await item.snapshot().isOn == true)
        clock.value += 899
        #expect(await item.snapshot().isOn == true)
        clock.value += 1
        #expect(await item.snapshot().isOn == false)
        #expect(!assertion.isActive)
    }

    /// A new switch with the same settings, as after quitting and opening Sneck.
    private func restart() async -> KeepAwakeSwitch {
        assertion.stop()
        fixture.helper.sleepDisabled = false
        let item = make()
        await item.restore()
        return item
    }

    @Test func staysOnAfterARestart() async throws {
        try await make().perform(.set(true))
        let restarted = await restart()
        #expect(await restarted.snapshot().isOn == true)
        try await restarted.perform(.set(false))
        #expect(await restart().snapshot().isOn == false)
    }

    @Test func aRestartDoesNotExtendTheDeadline() async throws {
        try await make().perform(.select(optionID: "900"))
        clock.value += 600
        let restarted = await restart()
        #expect(await restarted.snapshot().isOn == true)
        clock.value += 300
        #expect(await restarted.snapshot().isOn == false)

        try await restarted.perform(.set(true))
        clock.value += 901
        #expect(await restart().snapshot().isOn == false)
    }

    @Test func aRestartWithoutTheHelperLeavesOutOnlyTheLidOption() async throws {
        try await make().perform(.select(optionID: "lid"))
        #expect(await restart().snapshot().isOn == true)
        #expect(fixture.helper.sleepDisabled)

        fixture.helper.error = .permissionRequired(.helper)
        let restarted = await restart()
        #expect(await restarted.snapshot().isOn == true)
        #expect(await restarted.snapshot().options.last?.isSelected == false)
        fixture.helper.error = nil
        try await restarted.perform(.select(optionID: "lid"))
        #expect(fixture.helper.sleepDisabled)
    }

    @Test func lidOptionIsUndoneWhenSwitchedOff() async throws {
        let item = make()
        try await item.perform(.select(optionID: "lid"))
        #expect(fixture.helper.sleepDisabled)
        try await item.perform(.set(false))
        #expect(!fixture.helper.sleepDisabled)
    }

    @Test func lidOptionStopsBeforeTheBatteryRunsOut() async throws {
        let item = make()
        try await item.perform(.select(optionID: "lid"))
        battery.value = Battery(percent: 20, isDischarging: true)
        #expect(await item.snapshot().isOn == false)
        #expect(!fixture.helper.sleepDisabled)
    }

    @Test func withoutTheHelperTheLidOptionIsNotShownAsOn() async throws {
        fixture.helper.error = .permissionRequired(.helper)
        let item = make()
        await #expect(throws: SwitchError.permissionRequired(.helper)) { try await item.perform(.select(optionID: "lid")) }
        #expect(!fixture.settings.keepAwakeWithLidClosed)
        // The ordinary part still works.
        #expect(await item.snapshot().isOn == true)
    }

    @Test func desktopsHaveNoLidOption() async {
        battery.value = nil
        #expect(await make().snapshot().options.map(\.id) == ["0", "900", "3600", "10800"])
    }
}

@MainActor
final class FakeDisplay: DisplayControlling {
    var modes = [DisplayMode(width: 1800, height: 1169, isHiDPI: true), DisplayMode(width: 1512, height: 982, isHiDPI: true)]
    lazy var currentMode: DisplayMode? = modes[1]
    var permanent: [String] = []
    func use(_ mode: DisplayMode, permanently: Bool) throws {
        currentMode = mode
        if permanently { permanent.append(mode.id) }
    }
    func observe(_ onChange: @escaping @MainActor () -> Void) {}
}

@MainActor
struct PowerTests {
    nonisolated static let proOutput = """
    Battery Power:
     Sleep On Power Button 1
     powermode            1
     powernap             1
    AC Power:
     powermode            2
    """
    nonisolated static let airOutput = "Battery Power:\n lowpowermode         1\nAC Power:\n lowpowermode         0\n"

    @Test func pmsetParsing() {
        #expect(Pmset.mode(customOutput: Self.proOutput, onBattery: true) == .low)
        #expect(Pmset.mode(customOutput: Self.proOutput, onBattery: false) == .high)
        #expect(Pmset.mode(customOutput: Self.airOutput, onBattery: false) == .automatic)
        #expect(Pmset.supportedModes(capabilities: " lowpowermode\n highpowermode", customOutput: Self.proOutput) == [.low, .automatic, .high])
        #expect(Pmset.supportedModes(capabilities: " lowpowermode", customOutput: Self.airOutput) == [.low, .automatic])
        #expect(Pmset.supportedModes(capabilities: " sleep", customOutput: "AC Power:\n sleep 1").isEmpty)
    }

    @Test func pmsetArgumentsMatchTheMac() {
        #expect(Pmset.arguments(for: .high, customOutput: Self.proOutput) == ["-a", "powermode", "2"])
        #expect(Pmset.arguments(for: .low, customOutput: Self.airOutput) == ["-a", "lowpowermode", "1"])
        #expect(Pmset.arguments(for: .high, customOutput: Self.airOutput) == nil)
        #expect(Pmset.isSleepDisabled(liveOutput: "System-wide power settings:\n SleepDisabled\t\t1\n"))
        #expect(!Pmset.isSleepDisabled(liveOutput: " SleepDisabled 0"))
    }

    @Test func energyModeNeedsHighPower() async {
        let runner = FakeRunner(respond: { ProcessResult(status: 0, output: $0 == ["-g", "cap"] ? " lowpowermode" : PowerTests.airOutput) })
        let service = PowerModeService(runner: runner, helper: FakeHelper(), battery: { nil })
        #expect(await EnergyModeSwitch(toggleDescriptor, service).snapshot() == .unsupported("unsupported.energyMode"))
        #expect(await PowerModeSwitches.lowPower(toggleDescriptor, service).snapshot().isOn == false)
    }

    @Test func anUnconfirmedResolutionIsReverted() async {
        let fixture = Fixture(), display = FakeDisplay()
        fixture.prompts.answer = false
        let item = ResolutionSwitch(toggleDescriptor, settings: fixture.settings, prompts: fixture.prompts, display: display)
        await #expect(throws: SwitchError.cancelled) { try await item.perform(.select(optionID: "1800x1169@2x")) }
        #expect(display.currentMode?.id == "1512x982@2x")
        #expect(display.permanent == ["1512x982@2x"])
    }

    @Test func resolutionSwitchesBetweenTwoModes() async throws {
        let fixture = Fixture(), display = FakeDisplay()
        let item = ResolutionSwitch(toggleDescriptor, settings: fixture.settings, prompts: fixture.prompts, display: display)
        await #expect(throws: SwitchError.configurationRequired) { try await item.perform(.set(true)) }
        fixture.settings.preferredMode = "1800x1169@2x"
        try await item.perform(.set(true))
        #expect(await item.snapshot().isOn == true)
        try await item.perform(.set(false))
        #expect(display.currentMode?.id == "1512x982@2x")
    }

    struct FakeLimiter: ChargeLimiting {
        let limit = Shared(0)
        var isSupported = true
        func current() -> Int? { limit.value }
        func choices() -> [Int] { [80, 85, 90, 95] }
        func set(_ percent: Int?) -> Bool { limit.value = percent ?? 0; return true }
    }

    @Test func chargingRemembersTheLimitChosenElsewhere() async throws {
        let fixture = Fixture(), limiter = FakeLimiter()
        limiter.limit.value = 90
        let item = ChargingSwitch(toggleDescriptor, settings: fixture.settings, limiter: limiter, battery: { Battery(percent: 50, isDischarging: false) })
        #expect(await item.snapshot().isOn == true)
        try await item.perform(.set(false))
        #expect(await item.snapshot().isOn == false)
        try await item.perform(.set(true))
        #expect(limiter.limit.value == 90)
    }

    @Test func chargingNeedsABatteryAndSystemSupport() async {
        let settings = Fixture().settings
        let desktop = ChargingSwitch(toggleDescriptor, settings: settings, limiter: FakeLimiter(), battery: { nil })
        #expect(await desktop.snapshot() == .unsupported("unsupported.battery"))
        let old = ChargingSwitch(toggleDescriptor, settings: settings, limiter: FakeLimiter(isSupported: false),
                                 battery: { Battery(percent: 50, isDischarging: true) })
        #expect(await old.snapshot() == .unsupported("unsupported.chargeLimit"))
    }
}

@MainActor
struct DeviceTests {
    @Test func headphonesAskForPermissionThenForADevice() async {
        let settings = Fixture().settings
        let denied = HeadphonesSwitch(toggleDescriptor, settings: settings, isAllowed: { false }, controller: { fatalError("must not touch Bluetooth") })
        _ = await denied.snapshot()
        await #expect(throws: SwitchError.permissionRequired(.bluetooth)) { try await denied.perform(.set(true)) }
    }

    @Test func musicStateIsUnknownWithoutPermission() async throws {
        let scripting = FakeScripting(allowed: false)
        let item = PlayMusicSwitch(toggleDescriptor, scripting: scripting, isRunning: { $0 == "com.apple.Music" })
        #expect(await item.snapshot().isOn == nil)
        #expect(scripting.scripts.value.isEmpty)
        try await item.perform(.trigger)
        #expect(scripting.scripts.value == ["tell application id \"com.apple.Music\" to playpause"])
    }

    @Test func thePlayerThatIsPlayingWins() async throws {
        let scripting = FakeScripting(respond: { $0.contains("com.apple.Music") ? "playing" : "paused" })
        let item = PlayMusicSwitch(toggleDescriptor, scripting: scripting, isRunning: { _ in true })
        #expect(await item.snapshot() == SwitchSnapshot(isOn: true, subtitle: "Music"))
    }

    @Test func focusStateIsUnknownWithoutAccess() {
        #expect(DoNotDisturbSwitch.isFocusOn(nil) == nil)
        #expect(DoNotDisturbSwitch.isFocusOn(Data(#"{"data":[{}]}"#.utf8)) == false)
        #expect(DoNotDisturbSwitch.isFocusOn(Data(#"{"data":[{"storeAssertionRecords":[{}]}]}"#.utf8)) == true)
    }

    @Test func reverseIsTheOppositeOfNatural() async throws {
        let fixture = Fixture(), natural = Shared<Bool?>(nil)
        let item = InputSwitches.reverseScrolling(toggleDescriptor, fixture.services) { natural.value = $0; return true }
        #expect(await item.snapshot().isOn == false)
        try await item.perform(.set(true))
        #expect(natural.value == false)
        #expect(await item.snapshot().isOn == true)
    }
}

@MainActor
struct MaintenanceTests {
    @Test func trashIsNotCountedWithoutPermission() async {
        var fixture = Fixture()
        fixture.scripting = FakeScripting(allowed: false)
        let item = CleanupSwitches.emptyTrash(toggleDescriptor, fixture.services)
        #expect(await item.snapshot().subtitle == nil)
        #expect(fixture.scripting.scripts.value.isEmpty)
    }

    @Test func decliningKeepsTheTrash() async {
        var fixture = Fixture()
        fixture.scripting = FakeScripting(respond: { _ in "3" })
        fixture.prompts.answer = false
        let item = CleanupSwitches.emptyTrash(toggleDescriptor, fixture.services)
        await #expect(throws: SwitchError.cancelled) { try await item.perform(.trigger) }
        #expect(!fixture.scripting.scripts.value.contains { $0.contains("empty trash") })
    }

    @Test func pasteboardIsCleared() async throws {
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        pasteboard.setString("secret", forType: .string)
        try await CleanupSwitches.emptyPasteboard(toggleDescriptor, pasteboard).perform(.trigger)
        #expect(pasteboard.string(forType: .string) == nil)
    }

    @Test func aDiskInUseIsReportedAndTheOthersStillEject() async {
        let mounted = Shared(["Busy", "USB"].map { Volume(url: URL(filePath: "/Volumes/\($0)"), name: $0) })
        let item = EjectDiskSwitch(toggleDescriptor, volumes: { mounted.value }, eject: { url in
            if url.lastPathComponent == "Busy" { throw CocoaError(.fileWriteUnknown) }
            mounted.value.removeAll { $0.url == url }
        })
        await #expect(throws: SwitchError.failed(messageKey: "error.eject", detail: "Busy")) { try await item.perform(.trigger) }
        #expect(mounted.value.map(\.name) == ["Busy"])
    }

    /// Builds a home folder with Xcode data in it and returns it.
    private func makeHome() throws -> URL {
        let home = FileManager.default.temporaryDirectory.appending(path: "SneckTests-\(UUID().uuidString)")
        let xcode = home.appending(path: "Library/Developer/Xcode")
        for path in ["DerivedData/App-abc/Build", "Archives/2026-01-01", "iOS DeviceSupport/19.0", "UserData"] {
            let folder = xcode.appending(path: path)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(count: 10_000).write(to: folder.appending(path: "file"))
        }
        return home
    }

    @Test func onlyDerivedDataIsCleanedByDefault() async throws {
        let fixture = Fixture(), home = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        try await XcodeCacheSwitch(toggleDescriptor, fixture.services, home: home).perform(.trigger)
        let xcode = home.appending(path: "Library/Developer/Xcode")
        func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: xcode.appending(path: path).path) }
        #expect(!exists("DerivedData/App-abc"))
        #expect(exists("DerivedData") && exists("Archives/2026-01-01/file") && exists("iOS DeviceSupport/19.0/file") && exists("UserData/file"))
        #expect(fixture.prompts.asked == 1)
    }

    @Test func aCustomFolderIsNotEmptiedBlindly() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let custom = home.appending(path: "Documents")
        for name in ["Thesis", "App-xyz", "ModuleCache.noindex"] {
            try FileManager.default.createDirectory(at: custom.appending(path: name), withIntermediateDirectories: true)
        }
        try PropertyListSerialization.data(fromPropertyList: ["WorkspacePath": "/x"], format: .xml, options: 0)
            .write(to: custom.appending(path: "App-xyz/info.plist"))
        let items = XcodeCaches(home: home, customDerivedData: custom.path).items(archives: false, deviceSupport: false)
        #expect(Set(items.map(\.lastPathComponent)) == ["App-abc", "App-xyz", "ModuleCache.noindex"])
    }

    @Test func aLinkedDerivedDataFolderIsLeftAlone() throws {
        let home = try makeHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let derived = home.appending(path: "Library/Developer/Xcode/DerivedData")
        try FileManager.default.removeItem(at: derived)
        try FileManager.default.createSymbolicLink(at: derived, withDestinationURL: home.appending(path: "Library"))
        #expect(XcodeCaches(home: home, customDerivedData: nil).items(archives: false, deviceSupport: false).isEmpty)
    }
}

struct HelperInstallationTests {
    @Test func hostilePathsAreQuoted() throws {
        let script = try HelperInstallation.script(tool: "/tmp/a'; rm -rf ~ #", sha256: "00", requirement: "cdhash H\"ab\"", userID: 501)
        #expect(script.contains(#"cp '/tmp/a'\''; rm -rf ~ #' "$work/helper""#))
        #expect(HelperInstallation.appleScriptQuoted(#"a"b\c"#) == #""a\"b\\c""#)
    }

    @Test func theScriptIsValidShell() async throws {
        let script = try HelperInstallation.script(tool: "/tmp/it's", sha256: "00", requirement: "x", userID: 501)
        for text in [script, HelperInstallation.uninstallScript] {
            let result = try await SystemProcessRunner().run("/bin/sh", ["-n", "-c", text])
            #expect(result.status == 0, "\(result.error)")
        }
    }

    @Test func launchdStartsTheHelperOnDemandWithItsClient() throws {
        let data = try HelperInstallation.launchdPlist(requirement: "cdhash H\"ab\"", userID: 501)
        let plist = try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        #expect(plist["ProgramArguments"] as? [String] == [HelperConstants.toolPath, "cdhash H\"ab\"", "501"])
        #expect(plist["KeepAlive"] == nil)
    }
}
