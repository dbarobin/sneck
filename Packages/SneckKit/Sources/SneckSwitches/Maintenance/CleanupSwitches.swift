import AppKit
import SneckCore
import SneckSystem

@MainActor
enum CleanupSwitches {
    static func lockScreen(_ descriptor: SwitchDescriptor, _ services: Services,
                           lock: @escaping @MainActor () -> Bool = Session.lockScreen) -> BasicSwitch {
        BasicSwitch(action: descriptor) {
            if lock() { return }
            // Locks too, if a password is required right after the display turns off.
            try await services.runner.check("/usr/bin/pmset", ["displaysleepnow"])
        }
    }

    static func emptyPasteboard(_ descriptor: SwitchDescriptor, _ pasteboard: NSPasteboard = .general) -> BasicSwitch {
        BasicSwitch(descriptor, poll: .seconds(1), read: {
            // The types say whether there is anything, without reading the contents.
            let isEmpty = pasteboard.types?.isEmpty ?? true
            return SwitchSnapshot(subtitle: isEmpty ? tr("pasteboard.empty") : nil)
        }, write: { _ in pasteboard.clearContents() })
    }

    static let finder = "com.apple.finder"

    /// Finder does the work: counting the Trash directly would need Full Disk Access.
    static func emptyTrash(_ descriptor: SwitchDescriptor, _ services: Services) -> BasicSwitch {
        func count() async throws -> Int {
            let text = try await services.scripting.run("tell application id \"\(finder)\" to count items of trash", controlling: finder)
            return Int(text) ?? 0
        }
        return BasicSwitch(descriptor, poll: .seconds(3), read: {
            guard await services.scripting.isAllowed(finder), let items = try? await count() else { return SwitchSnapshot() }
            return SwitchSnapshot(subtitle: tr("count.items", items))
        }, write: { _ in
            let items = try await count()
            guard items > 0 else { return }
            if services.settings.confirmsDeletion {
                let confirmed = await services.prompts.confirm(title: tr("trash.confirm.title", items), message: tr("confirm.irreversible"),
                                                               button: tr("trash.confirm.button"), timeout: nil)
                guard confirmed else { throw SwitchError.cancelled }
            }
            // Sneck has already asked, so Finder's own question is off for this one time.
            _ = try await services.scripting.run("""
            tell application id "\(finder)"
                set asks to warns before emptying of trash
                set warns before emptying of trash to false
                try
                    with timeout of 600 seconds
                        empty trash
                    end timeout
                    set warns before emptying of trash to asks
                on error message number code
                    set warns before emptying of trash to asks
                    error message number code
                end try
            end tell
            """, controlling: finder)
        })
    }
}

struct Volume: Equatable, Sendable {
    let url: URL
    let name: String
}

@MainActor
final class EjectDiskSwitch: SwitchItem {
    let descriptor: SwitchDescriptor
    private let volumes: @Sendable () -> [Volume]
    private let eject: @Sendable (URL) throws -> Void

    init(_ descriptor: SwitchDescriptor, volumes: @escaping @Sendable () -> [Volume] = EjectDiskSwitch.externalVolumes,
         eject: @escaping @Sendable (URL) throws -> Void = { try NSWorkspace.shared.unmountAndEjectDevice(at: $0) }) {
        self.descriptor = descriptor
        self.volumes = volumes
        self.eject = eject
    }

    /// Removable, external and disk image volumes. Network shares are left alone.
    nonisolated static func externalVolumes() -> [Volume] {
        let keys: Set<URLResourceKey> = [.volumeNameKey, .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsInternalKey,
                                         .volumeIsLocalKey, .volumeIsRootFileSystemKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: Array(keys), options: .skipHiddenVolumes) ?? []
        return urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: keys), values.volumeIsLocal == true, values.volumeIsRootFileSystem != true,
                  values.volumeIsEjectable == true || values.volumeIsRemovable == true || values.volumeIsInternal == false else { return nil }
            return Volume(url: url, name: values.volumeName ?? url.lastPathComponent)
        }
    }

    func snapshot() async -> SwitchSnapshot {
        let volumes = volumes
        return SwitchSnapshot(subtitle: tr("count.disks", await offMain { volumes().count }))
    }

    func perform(_ intent: SwitchIntent) async throws {
        let volumes = volumes, eject = eject
        let failed = await offMain { () -> [String] in
            var failed: [String] = []
            for volume in volumes() {
                // Ejecting a disk also unmounts its other volumes.
                guard volumes().contains(volume) else { continue }
                do { try eject(volume.url) } catch { failed.append(volume.name) }
            }
            return failed
        }
        // A disk in use stays mounted: forcing it out could lose data.
        if !failed.isEmpty { throw SwitchError.failed(messageKey: "error.eject", detail: failed.joined(separator: ", ")) }
    }

    func startObserving(_ onChange: @escaping @MainActor () -> Void) {
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated(onChange)
            }
        }
    }
}
