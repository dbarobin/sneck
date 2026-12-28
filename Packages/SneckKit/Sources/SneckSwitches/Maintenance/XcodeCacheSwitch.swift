import AppKit
import SneckCore
import SneckSystem

/// Finds, measures and deletes Xcode's caches. Never follows symbolic links.
struct XcodeCaches: Sendable {
    let home: URL
    let customDerivedData: String?

    private var developer: URL { home.appending(path: "Library/Developer/Xcode") }

    func items(archives: Bool, deviceSupport: Bool) -> [URL] {
        var result: [URL] = []
        if let customDerivedData, customDerivedData.hasPrefix("/") {
            // This could be any folder, so take only what is recognizably Xcode's.
            result += children(URL(filePath: customDerivedData)).filter(Self.isDerivedData)
        }
        result += children(developer.appending(path: "DerivedData"))
        if archives { result += children(developer.appending(path: "Archives")) }
        if deviceSupport {
            for folder in children(developer) where folder.lastPathComponent.hasSuffix("DeviceSupport") { result += children(folder) }
        }
        return result
    }

    var exists: Bool { FileManager.default.fileExists(atPath: developer.path) }

    private func children(_ folder: URL) -> [URL] {
        // A linked folder leads somewhere the user may not expect to be emptied.
        guard (try? folder.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else { return [] }
        return (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    static func isDerivedData(_ url: URL) -> Bool {
        if url.lastPathComponent.hasSuffix(".noindex") { return true }
        let info = url.appending(path: "info.plist")
        guard let data = try? Data(contentsOf: info),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return false }
        return plist["WorkspacePath"] != nil
    }

    static func size(_ items: [URL]) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        func size(_ url: URL) -> Int64 {
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true else { return 0 }
            return Int64(values.totalFileAllocatedSize ?? 0)
        }
        var total: Int64 = 0
        for item in items {
            total += size(item)
            let files = FileManager.default.enumerator(at: item, includingPropertiesForKeys: Array(keys))
            while let file = files?.nextObject() as? URL { autoreleasepool { total += size(file) } }
        }
        return total
    }

    /// Returns how many items could not be deleted.
    static func delete(_ items: [URL]) -> Int {
        items.filter { (try? FileManager.default.removeItem(at: $0)) == nil }.count
    }
}

@MainActor
final class XcodeCacheSwitch: SwitchItem {
    let descriptor: SwitchDescriptor
    private let services: Services
    private let home: URL
    private var measured: (size: Int64, options: [Bool], date: Date)?

    init(_ descriptor: SwitchDescriptor, _ services: Services, home: URL = URL(filePath: NSHomeDirectory())) {
        self.descriptor = descriptor
        self.services = services
        self.home = home
    }

    private var caches: XcodeCaches {
        XcodeCaches(home: home, customDerivedData: services.defaults.string("IDECustomDerivedDataLocation", "com.apple.dt.Xcode"))
    }

    private func measure() async -> Int64 {
        let caches = caches, archives = services.settings.cleansArchives, support = services.settings.cleansDeviceSupport
        // Walking hundreds of thousands of files takes a while, so reuse a recent result.
        if let measured, measured.options == [archives, support], measured.date.timeIntervalSinceNow > -60 { return measured.size }
        let size = await offMain { XcodeCaches.size(caches.items(archives: archives, deviceSupport: support)) }
        measured = (size, [archives, support], .now)
        return size
    }

    func snapshot() async -> SwitchSnapshot {
        guard caches.exists else { return .unsupported("unsupported.xcode") }
        let size = await measure()
        return SwitchSnapshot(subtitle: size.formatted(.byteCount(style: .file).locale(L10n.shared.locale)))
    }

    func perform(_ intent: SwitchIntent) async throws {
        let caches = caches, archives = services.settings.cleansArchives, support = services.settings.cleansDeviceSupport
        let items = await offMain { caches.items(archives: archives, deviceSupport: support) }
        guard !items.isEmpty else { return }
        if services.settings.confirmsDeletion {
            let size = await measure().formatted(.byteCount(style: .file).locale(L10n.shared.locale))
            let isOpen = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dt.Xcode").isEmpty
            var message = tr(archives ? "xcode.confirm.archives" : "xcode.confirm.message")
            if isOpen { message += "\n" + tr("xcode.confirm.open") }
            guard await services.prompts.confirm(title: tr("xcode.confirm.title", size), message: message,
                                                 button: tr("xcode.confirm.button"), timeout: nil) else { throw SwitchError.cancelled }
        }
        measured = nil
        let failures = await offMain { XcodeCaches.delete(items) }
        if failures > 0 { throw SwitchError.failed(messageKey: "error.xcode") }
    }
}
