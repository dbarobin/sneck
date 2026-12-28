import SneckCore
import SneckSwitches
import SneckSystem
import SwiftUI

/// The options of one switch, on the right of Customize.
struct SwitchSettingsView: View {
    let model: AppModel
    let id: SwitchID

    static func exists(for id: SwitchID) -> Bool {
        [.keepAwake, .headphones, .charging, .resolution, .xcodeCache, .emptyTrash, .doNotDisturb, .screenClean, .lockKeyboard,
         .lowPower, .energyMode].contains(id)
    }

    var body: some View {
        switch id {
        case .keepAwake: KeepAwakeSettings(model: model, settings: model.settings)
        case .headphones: HeadphonesSettings(model: model, settings: model.settings)
        case .charging: ChargingSettings(model: model)
        case .resolution: ResolutionSettings(model: model, settings: model.settings)
        case .xcodeCache: XcodeSettings(model: model, settings: model.settings)
        case .emptyTrash: ConfirmationSetting(settings: model.settings)
        case .doNotDisturb: FocusSettings(model: model, settings: model.settings)
        case .screenClean, .lockKeyboard: InputLockSettings(settings: model.settings)
        case .lowPower, .energyMode: Note(tr("settings.helperNote"))
        default: EmptyView()
        }
    }
}

private struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
}

private struct ConfirmationSetting: View {
    @Bindable var settings: SwitchSettings
    var body: some View { Toggle(tr("settings.confirm"), isOn: $settings.confirmsDeletion) }
}

private struct KeepAwakeSettings: View {
    let model: AppModel
    @Bindable var settings: SwitchSettings

    var body: some View {
        Picker(tr("keepAwake.duration"), selection: $settings.keepAwakeDuration) {
            Text(tr("duration.indefinitely")).tag(0)
            Text(tr("duration.minutes", 15)).tag(900)
            Text(tr("duration.hours", 1)).tag(3600)
            Text(tr("duration.hours", 3)).tag(10800)
        }
        Toggle(tr("keepAwake.allowDisplaySleep"), isOn: $settings.keepAwakeAllowsDisplaySleep)
        if Battery.current() != nil {
            Divider()
            Toggle(tr("keepAwake.lid"), isOn: $settings.keepAwakeWithLidClosed)
            Picker(tr("keepAwake.floor"), selection: $settings.keepAwakeBatteryFloor) {
                ForEach([10, 20, 30, 50], id: \.self) { Text(verbatim: "\($0)%").tag($0) }
            }
            .disabled(!settings.keepAwakeWithLidClosed)
            Note(tr("keepAwake.lidNote"))
        }
        Note(tr("keepAwake.applies"))
    }
}

private struct HeadphonesSettings: View {
    let model: AppModel
    @Bindable var settings: SwitchSettings
    @State private var devices: [BluetoothHeadphones]?

    var body: some View {
        Group {
            if let devices {
                if devices.isEmpty {
                    Note(tr("headphones.empty"))
                } else {
                    Picker(tr("headphones.device"), selection: Binding(get: { settings.headphonesAddress }, set: { address in
                        settings.headphonesName = devices.first { $0.id == address }?.name
                        settings.headphonesAddress = address
                        Task { await model.store.refresh(.headphones) }
                    })) {
                        Text(tr("headphones.none")).tag(String?.none)
                        ForEach(devices) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .pickerStyle(.radioGroup)
                }
                Toggle(tr("headphones.output"), isOn: $settings.headphonesTakeOutput)
            } else {
                Note(tr("headphones.permission"))
                Button(tr("headphones.allow")) { model.permissions.requestBluetooth() }
            }
        }
        .task {
            while !Task.isCancelled, devices == nil {
                if model.permissions.bluetoothAllowed { devices = SystemHeadphones().paired() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }
}

private struct ChargingSettings: View {
    let model: AppModel

    var body: some View {
        let snapshot = model.store.snapshots[.charging]
        Group {
            if case .unsupported(let key) = snapshot?.availability {
                Note(tr(key))
            } else if let options = snapshot?.options, !options.isEmpty {
                Text(tr("charging.limit"))
                Picker(tr("charging.limit"), selection: Binding(get: { options.first(where: \.isSelected)?.id ?? "" }, set: { id in
                    if let option = options.first(where: { $0.id == id }) { model.select(option, for: .charging) }
                })) {
                    ForEach(options) { Text($0.title).tag($0.id) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            Note(tr("charging.note"))
            Button(tr("charging.open")) {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Battery-Settings.extension") { NSWorkspace.shared.open(url) }
            }
        }
        .task { await model.store.refresh(.charging) }
    }
}

private struct ResolutionSettings: View {
    let model: AppModel
    @Bindable var settings: SwitchSettings

    var body: some View {
        let options = model.store.snapshots[.resolution]?.options ?? []
        Group {
            picker(tr("resolution.preferred"), $settings.preferredMode, options)
            picker(tr("resolution.usual"), $settings.usualMode, options)
            Note(tr("resolution.note"))
        }
        .task { await model.store.refresh(.resolution) }
        .onChange(of: settings.preferredMode) { Task { await model.store.refresh(.resolution) } }
    }

    private func picker(_ title: String, _ selection: Binding<String?>, _ options: [SwitchOption]) -> some View {
        Picker(title, selection: selection) {
            Text(tr("resolution.unset")).tag(String?.none)
            ForEach(options) { Text($0.title).tag(Optional($0.id)) }
        }
    }
}

private struct XcodeSettings: View {
    let model: AppModel
    @Bindable var settings: SwitchSettings

    var body: some View {
        Group {
            Toggle(isOn: .constant(true)) { Text(verbatim: "DerivedData") }.disabled(true)
            Toggle(isOn: $settings.cleansDeviceSupport) { Text(verbatim: "Device Support") }
            Toggle(isOn: $settings.cleansArchives) { Text(verbatim: "Archives") }
            Note(tr("xcode.note"))
            Divider()
            ConfirmationSetting(settings: settings)
        }
        .onChange(of: [settings.cleansArchives, settings.cleansDeviceSupport]) { Task { await model.store.refresh(.xcodeCache) } }
    }
}

private struct FocusSettings: View {
    let model: AppModel
    @Bindable var settings: SwitchSettings
    @State private var shortcuts: [String] = []

    var body: some View {
        Group {
            Note(tr("focus.steps"))
            Button(tr("focus.open")) {
                if let url = URL(string: "shortcuts://create-shortcut") { NSWorkspace.shared.open(url) }
            }
            HStack {
                Picker(tr("focus.shortcut"), selection: $settings.focusShortcut) {
                    Text(tr("focus.unset")).tag(String?.none)
                    ForEach(shortcuts, id: \.self) { Text($0).tag(Optional($0)) }
                }
                Button { Task { await load() } } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel(tr("focus.reload"))
            }
            Note(tr("focus.note"))
        }
        .task { await load() }
        .onChange(of: settings.focusShortcut) { Task { await model.store.refresh(.doNotDisturb) } }
    }

    private func load() async {
        let result = try? await SystemProcessRunner().run("/usr/bin/shortcuts", ["list"])
        var names = Set((result?.output ?? "").split(separator: "\n").map(String.init))
        // Keep the choice visible even if the list cannot be read.
        if let chosen = settings.focusShortcut { names.insert(chosen) }
        shortcuts = names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }
}

private struct InputLockSettings: View {
    @Bindable var settings: SwitchSettings

    var body: some View {
        Picker(tr("lock.limit"), selection: $settings.inputLockLimit) {
            ForEach([1, 5, 15, 30], id: \.self) { Text(tr("duration.minutes", $0)).tag($0) }
            Text(tr("lock.never")).tag(0)
        }
        Note(tr("lock.note", Int(InputBlocker.holdDuration)))
    }
}
