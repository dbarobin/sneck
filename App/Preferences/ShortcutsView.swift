import AppKit
import SneckCore
import SwiftUI

struct ShortcutsView: View {
    let model: AppModel
    @State private var recording: SwitchID?
    @State private var problem: (id: SwitchID, text: String)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("shortcut.hint")).font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 4)
            List(model.store.allSwitches) { descriptor in
                HStack(spacing: 10) {
                    SwitchIcon(descriptor: descriptor, size: 26)
                    Text(model.title(descriptor))
                    Spacer()
                    if let problem, problem.id == descriptor.id { Text(problem.text).font(.system(size: 11)).foregroundStyle(.red) }
                    recorder(descriptor)
                }
                .frame(height: 36)
                .listRowSeparator(.hidden)
            }
            .listStyle(.inset)
            .scrollContentBackground(.hidden)
            .card()
        }
        .padding(18)
        .preferencesBackground()
    }

    private func recorder(_ descriptor: SwitchDescriptor) -> some View {
        let id = descriptor.id, combo = model.preferences.shortcuts[id], isRecording = recording == id
        return HStack(spacing: 6) {
            if combo != nil, !isRecording {
                Button { _ = model.setShortcut(nil, for: id) } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.tertiary)
                    .help(tr("shortcut.clear")).accessibilityLabel(tr("shortcut.clear"))
            }
            Button {
                problem = nil
                recording = isRecording ? nil : id
            } label: {
                Group {
                    if isRecording {
                        Text(tr("shortcut.press")).foregroundStyle(Color.accentBlue)
                    } else if let combo {
                        HStack(spacing: 3) { ForEach(Array(combo.keys.enumerated()), id: \.offset) { KeyCap($0.element) } }
                    } else {
                        Text(tr("shortcut.record")).foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 11))
                .frame(width: 164, height: 26)
                .background(isRecording ? Color.accentBlue.opacity(0.1) : .primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(isRecording ? Color.accentBlue : .primary.opacity(0.08)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(model.title(descriptor)), \(combo?.display ?? tr("shortcut.record"))")
        }
        .background { if isRecording { KeyRecorder { finish($0, id) } } }
    }

    private func finish(_ result: KeyRecorder.Result, _ id: SwitchID) {
        problem = nil
        switch result {
        case .cancel: recording = nil
        case .clear:
            _ = model.setShortcut(nil, for: id)
            recording = nil
        case .needsModifier: problem = (id, tr("shortcut.needsModifier"))
        case .combo(let combo):
            if let text = model.setShortcut(combo, for: id) { problem = (id, text) } else { recording = nil }
        }
    }
}

private struct KeyCap: View {
    let text: String
    @Environment(\.colorScheme) private var colorScheme
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 5)
            .frame(minWidth: 19, minHeight: 18)
            .background(colorScheme == .dark ? Color(white: 0.32) : .white, in: RoundedRectangle(cornerRadius: 4.5, style: .continuous))
            .shadow(color: .black.opacity(0.28), radius: 0.5, y: 0.75)
    }
}

/// Receives key presses while it exists.
private struct KeyRecorder: NSViewRepresentable {
    enum Result { case combo(KeyCombo), needsModifier, clear, cancel }
    let onResult: (Result) -> Void

    final class Coordinator {
        var monitor: Any?
        var onResult: ((Result) -> Void)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let coordinator = context.coordinator
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let plain = event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty
            let result: Result = switch event.keyCode {
            case 53 where plain: .cancel
            case 51 where plain, 117 where plain: .clear
            default: KeyCombo(event).map(Result.combo) ?? .needsModifier
            }
            coordinator.onResult?(result)
            return nil
        }
        return NSView()
    }

    func updateNSView(_ view: NSView, context: Context) { context.coordinator.onResult = onResult }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
    }
}
