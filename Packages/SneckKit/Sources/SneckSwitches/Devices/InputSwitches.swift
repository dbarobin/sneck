import AppKit
import SneckCore
import SneckSystem

@MainActor
enum InputSwitches {
    static func muteMicrophone(_ descriptor: SwitchDescriptor, _ microphone: any MicrophoneControlling = SystemMicrophone()) -> BasicSwitch {
        BasicSwitch(descriptor, poll: nil, observe: { microphone.observe($0) }, read: {
            guard let isMuted = microphone.isMuted else { return .unsupported("unsupported.microphone") }
            return SwitchSnapshot(isOn: isMuted)
        }, write: { try microphone.setMuted($0) })
    }

    /// On means the opposite of "Natural scrolling", which macOS turns on by default.
    static func reverseScrolling(_ descriptor: SwitchDescriptor, _ services: Services,
                                 set: @escaping @MainActor (Bool) -> Bool = Session.setNaturalScrolling) -> BasicSwitch {
        let key = "com.apple.swipescrolldirection"
        return BasicSwitch(descriptor, observe: Observe.distributed("SwipeScrollDirectionDidChangeNotification"), read: {
            SwitchSnapshot(isOn: !(services.defaults.bool(key, SystemDefaults.global) ?? true))
        }, write: { reversed in
            guard set(!reversed) else { throw SwitchError.failed(messageKey: "error.system") }
            services.defaults.set(!reversed, key, SystemDefaults.global)
        })
    }
}

/// Controls Music or Spotify, whichever is running.
@MainActor
final class PlayMusicSwitch: SwitchItem {
    struct Player: Equatable {
        let name: String, bundleID: String, notification: String
        static let music = Player(name: "Music", bundleID: "com.apple.Music", notification: "com.apple.Music.playerInfo")
        static let spotify = Player(name: "Spotify", bundleID: "com.spotify.client", notification: "com.spotify.client.PlaybackStateChanged")
        static let all = [spotify, music]
    }

    let descriptor: SwitchDescriptor
    private let scripting: any Scripting
    private let isRunning: @MainActor (String) -> Bool

    init(_ descriptor: SwitchDescriptor, scripting: any Scripting, isRunning: @escaping @MainActor (String) -> Bool = {
        !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
    }) {
        self.descriptor = descriptor
        self.scripting = scripting
        self.isRunning = isRunning
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) {
        Observe.distributed(Player.music.notification, Player.spotify.notification)(onChange)
    }

    private func isPlaying(_ player: Player) async -> Bool {
        let state = try? await scripting.run("tell application id \"\(player.bundleID)\" to player state as text", controlling: player.bundleID)
        return state == "playing"
    }

    /// The running player that is playing, or else the first one running.
    private func current() async -> (player: Player, isPlaying: Bool)? {
        var first: (Player, Bool)?
        for player in Player.all where isRunning(player.bundleID) {
            guard await scripting.isAllowed(player.bundleID) else {
                first = first ?? (player, false)
                continue
            }
            if await isPlaying(player) { return (player, true) }
            first = first ?? (player, false)
        }
        return first
    }

    func snapshot() async -> SwitchSnapshot {
        guard let (player, isPlaying) = await current() else { return SwitchSnapshot() }
        // Without permission the state is unknown, so the row acts as a play/pause button.
        let known = await scripting.isAllowed(player.bundleID)
        return SwitchSnapshot(isOn: known ? isPlaying : nil, subtitle: player.name)
    }

    func perform(_ intent: SwitchIntent) async throws {
        let player = await current()?.player ?? .music
        let command = switch intent {
        case .set(true): "play"
        case .set(false): "pause"
        default: "playpause"
        }
        _ = try await scripting.run("tell application id \"\(player.bundleID)\" to \(command)", controlling: player.bundleID)
    }
}

/// macOS refuses direct access to Focus, so this runs a shortcut the user has made.
@MainActor
final class DoNotDisturbSwitch: SwitchItem {
    nonisolated static let assertions = URL(filePath: NSHomeDirectory()).appending(path: "Library/DoNotDisturb/DB/Assertions.json")

    let descriptor: SwitchDescriptor
    let visiblePollInterval: Duration? = .seconds(3)
    private let settings: SwitchSettings
    private let runner: any ProcessRunning
    private let load: @Sendable () -> Data?

    init(_ descriptor: SwitchDescriptor, settings: SwitchSettings, runner: any ProcessRunning,
         load: @escaping @Sendable () -> Data? = { try? Data(contentsOf: DoNotDisturbSwitch.assertions) }) {
        self.descriptor = descriptor
        self.settings = settings
        self.runner = runner
        self.load = load
    }

    /// `nil` unless the user has given Sneck Full Disk Access.
    nonisolated static func isFocusOn(_ data: Data?) -> Bool? {
        guard let data, let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let stores = root["data"] as? [[String: Any]] else { return nil }
        return stores.contains { !(($0["storeAssertionRecords"] as? [Any]) ?? []).isEmpty }
    }

    func snapshot() async -> SwitchSnapshot {
        guard settings.focusShortcut != nil else { return SwitchSnapshot(isOn: nil, subtitle: tr("focus.setup")) }
        let load = load
        return SwitchSnapshot(isOn: await offMain { Self.isFocusOn(load()) })
    }

    func perform(_ intent: SwitchIntent) async throws {
        guard let shortcut = settings.focusShortcut else { throw SwitchError.configurationRequired }
        try await runner.check("/usr/bin/shortcuts", ["run", shortcut])
    }
}
