#if DEBUG
import AppKit
import SneckCore
import SneckSwitches
import SneckSystem
import SwiftUI

/// `Sneck --snapshots <folder>` draws the windows with sample data, for the README and for
/// checking the layout. It reads and changes no system setting.
@MainActor
enum Snapshots {
    private final class SampleSwitch: SwitchItem {
        let descriptor: SwitchDescriptor
        init(_ descriptor: SwitchDescriptor) { self.descriptor = descriptor }
        func perform(_ intent: SwitchIntent) async throws {}

        func snapshot() async -> SwitchSnapshot {
            switch descriptor.id {
            case .keepAwake: SwitchSnapshot(isOn: true, subtitle: tr("keepAwake.indefinitely"),
                                            options: [SwitchOption(id: "0", title: tr("duration.indefinitely"), isSelected: true)])
            case .headphones: SwitchSnapshot(title: "AirPods Pro")
            case .emptyTrash: SwitchSnapshot(subtitle: tr("count.items", 12))
            case .charging: SwitchSnapshot(isOn: true, subtitle: tr("charging.on", 80), options: [80, 85, 90, 95].map {
                SwitchOption(id: "\($0)", title: "\($0)%", isSelected: $0 == 80)
            })
            case .energyMode: .unsupported("unsupported.energyMode")
            case .doNotDisturb: SwitchSnapshot(isOn: nil)
            default: SwitchSnapshot()
            }
        }
    }

    static func write(to folder: URL) async {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let suite = "io.github.dbarobin.sneck.snapshots"
        for language in [AppLanguage.en, .zhHans] {
            for appearance in [AppAppearance.light, .dark] {
                UserDefaults.standard.removePersistentDomain(forName: suite)
                guard let defaults = UserDefaults(suiteName: suite) else { return }
                let preferences = AppPreferences(defaults: defaults)
                preferences.language = language
                preferences.appearance = appearance
                preferences.usageCount = 1234
                let model = AppModel(preferences: preferences, settings: SwitchSettings(defaults: defaults), permissions: PermissionCenter(),
                                     helper: HelperClient(runner: SystemProcessRunner())) { helper, dialogs in sampleRegistry(helper, dialogs, defaults) }
                preferences.setShortcut(KeyCombo(keyCode: 2, modifiers: 256 | 2048), for: "darkMode")
                model.applyAppearance()
                for descriptor in model.store.allSwitches { await model.store.refresh(descriptor.id) }
                let suffix = (language == .en ? "en" : "zh") + "-" + appearance.rawValue + ".png"

                await save(DashboardView(model: model, maxListHeight: 900).background(.background), folder.appending(path: "panel-\(suffix)"))
                for tab in PreferencesTab.allCases {
                    model.selectedSwitch = tab == .customize ? .keepAwake : nil
                    let view = tab.view(model).frame(width: PreferencesTab.size.width, height: PreferencesTab.size.height).background(.background)
                    await save(view, folder.appending(path: "\(tab)-\(suffix)"))
                }
                for id in [SwitchID.charging, .doNotDisturb, .xcodeCache] {
                    model.selectedSwitch = id
                    await save(PreferencesTab.customize.view(model).frame(width: PreferencesTab.size.width, height: PreferencesTab.size.height).background(.background),
                               folder.appending(path: "options-\(id.rawValue)-\(suffix)"))
                }
                await save(KeyboardLockBanner(state: LockState(), onUnlock: {}), folder.appending(path: "keyboard-\(suffix)"))
                await save(ScreenCleanView(state: LockState()).frame(width: 640, height: 400), folder.appending(path: "clean-\(suffix)"))
            }
        }
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    private static func sampleRegistry(_ helper: HelperClient, _ dialogs: Dialogs, _ defaults: UserDefaults) -> SwitchRegistry {
        let services = Services(settings: SwitchSettings(defaults: defaults), permissions: PermissionCenter(), runner: SystemProcessRunner(),
                                defaults: SystemDefaults(), scripting: SystemScripting(runner: SystemProcessRunner()), helper: helper,
                                prompts: dialogs, lockPresenter: LockOverlayController())
        var registry = SwitchRegistry()
        for descriptor in SwitchRegistry.standard(services).descriptors { registry.register(descriptor) { SampleSwitch($0) } }
        return registry
    }

    /// Draws in a window that is never shown, since some controls need one.
    private static func save(_ view: some View, _ url: URL) async {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(150))
        let scale = 2.0, size = host.bounds.size
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return }
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
    }
}
#endif
