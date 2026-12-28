import SneckCore
import SneckSwitches
import SwiftUI

struct CustomizeView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("customize.hint")).font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 4)
            HStack(spacing: 14) {
                List(selection: $model.selectedSwitch) {
                    ForEach(model.store.allSwitches) { descriptor in
                        CustomizeRow(model: model, descriptor: descriptor)
                            .tag(descriptor.id)
                            .listRowSeparator(.hidden)
                    }
                    .onMove { model.preferences.move(from: $0, to: $1) }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .frame(width: 284)
                .card()
                detail.frame(maxWidth: .infinity, maxHeight: .infinity).card()
            }
        }
        .padding(18)
        .preferencesBackground()
        .onAppear { if model.selectedSwitch == nil { model.selectedSwitch = model.store.allSwitches.first?.id } }
    }

    @ViewBuilder private var detail: some View {
        if let id = model.selectedSwitch, let descriptor = model.store.registry[id]?.descriptor {
            ScrollView {
                VStack(spacing: 0) {
                    SwitchIcon(descriptor: descriptor, size: 76).padding(.top, 26)
                    Text(model.title(descriptor)).font(.system(size: 17, weight: .semibold)).padding(.top, 12)
                    Text(tr(descriptor.infoKey))
                        .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                    if SwitchSettingsView.exists(for: id) {
                        Rectangle().fill(.primary.opacity(0.08)).frame(height: 1).padding(.vertical, 18)
                        VStack(alignment: .leading, spacing: 13) { SwitchSettingsView(model: model, id: id) }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        VStack(spacing: 3) {
                            Text(tr("customize.none")).foregroundStyle(.tertiary)
                            Link(tr("customize.suggest"), destination: Links.issues)
                        }
                        .font(.system(size: 11))
                        .padding(.top, 34)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
            .id(id)
        }
    }
}

private struct CustomizeRow: View {
    let model: AppModel
    let descriptor: SwitchDescriptor
    @State private var isHovered = false

    var body: some View {
        let isEnabled = model.preferences.enabled.contains(descriptor.id)
        HStack(spacing: 9) {
            Toggle(model.title(descriptor), isOn: Binding(get: { isEnabled }, set: { model.preferences.setEnabled(descriptor.id, $0) }))
                .toggleStyle(.checkbox).labelsHidden()
            SwitchIcon(descriptor: descriptor, size: 26).opacity(isEnabled ? 1 : 0.55)
            Text(model.title(descriptor)).foregroundStyle(isEnabled ? .primary : .secondary).lineLimit(1)
            Spacer()
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .opacity(isHovered ? 1 : 0.4)
                .help(tr("customize.drag"))
                .accessibilityHidden(true)
        }
        .frame(height: 34)
        .onHover { isHovered = $0 }
    }
}
