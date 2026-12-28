import SneckCore
import SwiftUI

/// A switch set into the surface: a bar on blue when on, a ring on grey when off. The knob gives
/// a little while pressed, then snaps across.
struct SneckToggle: View {
    let isOn: Bool
    var isPressed = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var track: LinearGradient {
        let colors: [Color] = isOn ? [Color(hex: 0x2F6BEE), Color(hex: 0x4A8CFF)]
            : colorScheme == .dark ? [Color(white: 0.27), Color(white: 0.36)] : [Color(white: 0.67), Color(white: 0.76)]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        Capsule()
            // The inner shadow and the light lower edge make it a groove rather than a pill.
            .fill(track.shadow(.inner(color: .black.opacity(isOn ? 0.28 : 0.22), radius: 1.5, y: 1)))
            .overlay(alignment: .bottom) {
                Capsule().strokeBorder(LinearGradient(colors: [.clear, .white.opacity(colorScheme == .dark ? 0.12 : 0.5)], startPoint: .center, endPoint: .bottom), lineWidth: 0.75)
            }
            .overlay(alignment: isOn ? .trailing : .leading) { knob.padding(.horizontal, isOn ? 9 : 5) }
            .frame(width: 44, height: 24)
            .opacity(isEnabled ? 1 : 0.38)
            .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.66), value: isOn)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: isPressed)
    }

    // One shape for both states, so the ring turns into the bar as it slides.
    private var knob: some View {
        RoundedRectangle(cornerRadius: 7, style: .continuous)
            .strokeBorder(LinearGradient(colors: [.white, Color(white: 0.92)], startPoint: .top, endPoint: .bottom), lineWidth: isOn ? 2.5 : 3.5)
            .frame(width: isOn ? (isPressed ? 8 : 5) : (isPressed ? 17 : 14), height: 14)
            .shadow(color: .black.opacity(0.3), radius: 1, y: 0.75)
    }
}

struct SneckButtonStyle: ButtonStyle {
    let isOn: Bool
    func makeBody(configuration: Configuration) -> some View {
        SneckToggle(isOn: isOn, isPressed: configuration.isPressed).contentShape(Capsule())
    }
}

/// The same switch for on/off options in Preferences.
struct SneckToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer(minLength: 12)
            Button { configuration.isOn.toggle() } label: { configuration.label }
                .buttonStyle(SneckButtonStyle(isOn: configuration.isOn))
                .accessibilityAddTraits(.isToggle)
                .accessibilityValue(tr(configuration.isOn ? "state.on" : "state.off"))
        }
    }
}

extension Color {
    static let accentBlue = Color(hex: 0x3A78F6)

    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
