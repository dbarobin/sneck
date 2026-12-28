import AppKit
import SneckCore
import SwiftUI

struct DashboardView: View {
    let model: AppModel
    let maxListHeight: CGFloat
    static let width: CGFloat = 324

    var body: some View {
        let switches = model.store.visibleSwitches
        VStack(spacing: 0) {
            if switches.isEmpty {
                VStack(spacing: 12) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56, height: 56).accessibilityHidden(true)
                    Text(tr("dashboard.empty")).font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(32)
            } else {
                ViewThatFits(in: .vertical) {
                    list(switches)
                    ScrollView { list(switches) }
                }
                .frame(maxHeight: maxListHeight)
            }
            Rectangle().fill(.primary.opacity(0.08)).frame(height: 1).padding(.horizontal, 14)
            footer
        }
        .frame(width: Self.width)
    }

    private func list(_ switches: [SwitchDescriptor]) -> some View {
        VStack(spacing: 2) {
            ForEach(switches) { SwitchRow(model: model, descriptor: $0) }
        }
        .padding(8)
    }

    private var footer: some View {
        HStack {
            FooterButton(symbol: "gearshape", label: tr("dashboard.settings")) { model.showPreferences(.general) }
            Spacer()
            Button(tr("dashboard.customize")) { model.showPreferences(.customize) }
                .buttonStyle(PillButtonStyle())
            Spacer()
            FooterButton(symbol: "power", label: tr("general.quit")) { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }
}

private struct FooterButton: View {
    let symbol: String, label: String
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(isHovered ? .primary : .secondary)
                .frame(width: 30, height: 30)
                .background(.primary.opacity(isHovered ? 0.08 : 0), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

private struct PillButtonStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 26)
            .frame(height: 28)
            .background(.primary.opacity(configuration.isPressed ? 0.15 : isHovered ? 0.1 : 0.06), in: Capsule())
            .contentShape(Capsule())
            .onHover { isHovered = $0 }
    }
}

struct SwitchRow: View {
    let model: AppModel
    let descriptor: SwitchDescriptor
    @State private var isHovered = false

    var body: some View {
        let snapshot = model.store.snapshots[descriptor.id] ?? SwitchSnapshot()
        let isBusy = model.store.busy.contains(descriptor.id)
        let isToggle = descriptor.kind == .toggle && snapshot.isOn != nil
        let isFinished = !isToggle && model.store.finished.contains(descriptor.id)
        let isOn = isToggle ? snapshot.isOn == true : isBusy || isFinished
        let unsupported: String? = if case .unsupported(let key) = snapshot.availability { tr(key) } else { nil }
        let message = model.messages[descriptor.id]
        let title = snapshot.title ?? model.title(descriptor)
        let subtitle = message ?? unsupported ?? (isFinished ? tr("action.done") : snapshot.subtitle)

        HStack(spacing: 11) {
            SwitchIcon(descriptor: descriptor)
                .saturation(unsupported == nil ? 1 : 0)
                .opacity(unsupported == nil ? 1 : 0.5)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(unsupported == nil ? .primary : .secondary)
                    .lineLimit(1)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(message != nil ? AnyShapeStyle(.red) : (isToggle && isOn) || isFinished ? AnyShapeStyle(Color.accentBlue) : AnyShapeStyle(.secondary))
                        .lineLimit(message == nil ? 1 : 3)
                        .monospacedDigit()
                        .help(subtitle)
                }
            }
            Spacer(minLength: 4)
            if !snapshot.options.isEmpty, unsupported == nil {
                OptionsMenu(model: model, id: descriptor.id, title: title, options: snapshot.options)
            }
            Button { model.activate(descriptor.id) } label: { EmptyView() }
                .buttonStyle(SneckButtonStyle(isOn: isOn))
                .disabled(unsupported != nil || isBusy)
                .accessibilityLabel(title)
                .accessibilityValue(isToggle ? tr(isOn ? "state.on" : "state.off") : "")
                .accessibilityAddTraits(isToggle ? .isToggle : .isButton)
        }
        .padding(.leading, 9)
        .padding(.trailing, 10)
        .padding(.vertical, 6)
        .frame(minHeight: 46)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isToggle && isOn ? AnyShapeStyle(Color.accentBlue.opacity(isHovered ? 0.15 : 0.1)) : AnyShapeStyle(.primary.opacity(isHovered ? 0.05 : 0)))
        }
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .contextMenu {
            Button(tr("dashboard.options")) { model.showPreferences(.customize, selecting: descriptor.id) }
            Button(tr("dashboard.remove")) { model.preferences.setEnabled(descriptor.id, false) }
        }
    }
}

private struct OptionsMenu: View {
    let model: AppModel
    let id: SwitchID
    let title: String
    let options: [SwitchOption]
    @State private var isHovered = false

    var body: some View {
        Menu {
            ForEach(options) { option in
                if option.separated { Divider() }
                Toggle(option.title, isOn: Binding(get: { option.isSelected }, set: { _ in model.select(option, for: id) }))
            }
        } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .background(.primary.opacity(isHovered ? 0.13 : 0.07), in: Circle())
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { isHovered = $0 }
        .accessibilityLabel(tr("dashboard.optionsFor", title))
    }
}
