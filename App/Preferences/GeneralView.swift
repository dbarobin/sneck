import AppKit
import SneckCore
import SneckSystem
import SwiftUI

struct GeneralView: View {
    let model: AppModel
    @State private var startsAtLogin = false
    @State private var helperStatus: HelperClient.Status?

    var body: some View {
        @Bindable var preferences = model.preferences
        ScrollView {
            VStack(spacing: 14) {
                group {
                    Toggle(tr("general.login"), isOn: Binding(get: { startsAtLogin }, set: { on in
                        model.setStartsAtLogin(on)
                        startsAtLogin = model.startsAtLogin
                    }))
                    .toggleStyle(SneckToggleStyle())
                    line
                    row(tr("general.icon")) {
                        Picker(tr("general.icon"), selection: $preferences.menuBarIcon) {
                            ForEach(MenuBarIcon.allCases, id: \.self) { icon in
                                Image(nsImage: icon.image).accessibilityLabel(icon.rawValue).tag(icon)
                            }
                        }
                    }
                    line
                    row(tr("general.language")) {
                        // A closure, because passing the method itself crashes the compiler of Xcode 26.6.
                        Picker(tr("general.language"), selection: Binding(get: { preferences.language }, set: { model.setLanguage($0) })) {
                            Text(tr("general.system")).tag(AppLanguage.system)
                            Text(verbatim: "English").tag(AppLanguage.en)
                            Text(verbatim: "简体中文").tag(AppLanguage.zhHans)
                        }
                    }
                    line
                    row(tr("general.appearance")) {
                        Picker(tr("general.appearance"), selection: $preferences.appearance) {
                            Text(tr("general.system")).tag(AppAppearance.system)
                            Text(tr("appearance.light")).tag(AppAppearance.light)
                            Text(tr("appearance.dark")).tag(AppAppearance.dark)
                        }
                        .onChange(of: preferences.appearance) { model.applyAppearance() }
                    }
                }
                group {
                    row(tr("general.permission"), caption: tr("permission.caption", PermissionCenter.inputControlName)) {
                        permissionBadge
                        Button(tr("permission.open")) { Task { await model.requestInputControl() } }
                    }
                    if let helperStatus, helperStatus != .notInstalled {
                        line
                        row(tr("general.helper"), caption: tr("helper.caption")) { helperButtons(helperStatus) }
                    }
                }
                group {
                    row(tr("general.updates"), caption: tr("updates.version", UpdateChecker.version, UpdateChecker.build)) { updates }
                    line
                    row(tr("general.support"), caption: tr("donate.hint")) {
                        Button(tr("general.feedback")) { NSWorkspace.shared.open(Links.issues) }
                        Button { NSWorkspace.shared.open(Links.sponsors) } label: { Label(tr("donate.sponsor"), systemImage: "heart") }
                        Button { NSWorkspace.shared.open(Links.donation) } label: { Label(tr("donate.action"), systemImage: "cup.and.saucer") }
                    }
                }
                Button(tr("general.quit")) { NSApp.terminate(nil) }.padding(.top, 2)
            }
            .padding(.horizontal, 44)
            .padding(.vertical, 22)
        }
        .preferencesBackground()
        .task {
            startsAtLogin = model.startsAtLogin
            helperStatus = await model.helper.status()
        }
        .task {
            // macOS does not announce permission changes.
            while !Task.isCancelled {
                model.permissions.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func group(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 11, content: content).padding(.horizontal, 16).padding(.vertical, 12).card()
    }

    private var line: some View { Rectangle().fill(.primary.opacity(0.07)).frame(height: 1) }

    private func row(_ title: String, caption: String? = nil, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let caption { Text(caption).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 16)
            content().labelsHidden().fixedSize()
        }
        .frame(minHeight: 24)
    }

    @ViewBuilder private var permissionBadge: some View {
        switch model.permissions.inputControl {
        case .granted: badge(tr("permission.granted"), "checkmark", .green)
        case .chosenAppsOnly: badge(tr("permission.limited"), "exclamationmark", .orange)
        case .denied: badge(tr("permission.denied"), "minus", .secondary)
        }
    }

    private func badge(_ text: String, _ symbol: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(color)
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background(color.opacity(0.13), in: Capsule())
    }

    @ViewBuilder private func helperButtons(_ status: HelperClient.Status) -> some View {
        if status == .outdated { Button(tr("helper.update.button")) { Task { if await model.installHelper() { helperStatus = .ready } } } }
        Button(tr("helper.remove")) {
            Task {
                try? await model.helper.uninstall()
                helperStatus = await model.helper.status()
            }
        }
    }

    @ViewBuilder private var updates: some View {
        switch model.updates.state {
        case .idle: EmptyView()
        case .checking: ProgressView().controlSize(.small)
        case .upToDate: Text(tr("updates.current")).font(.system(size: 11)).foregroundStyle(.secondary)
        case .available(let version, let page): Link(tr("updates.available", version), destination: page)
        case .failed: Text(tr("updates.failed")).font(.system(size: 11)).foregroundStyle(.secondary)
        }
        Button(tr("updates.check")) { Task { await model.updates.check() } }.disabled(model.updates.state == .checking)
    }
}
