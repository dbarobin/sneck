import SwiftUI

/// The raised surface that lists and options sit on.
struct Card: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        content
            .background(colorScheme == .dark ? Color.white.opacity(0.05) : .white, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(.primary.opacity(0.08)))
            .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.05), radius: 3, y: 1)
    }
}

extension View {
    func card() -> some View { modifier(Card()) }
    /// Slightly darker than a card, so that cards stand out.
    func preferencesBackground() -> some View { modifier(PreferencesBackground()) }
}

private struct PreferencesBackground: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        // The light window background is white on recent systems, the same as a card.
        content.background(colorScheme == .dark ? Color(nsColor: .windowBackgroundColor) : Color(hex: 0xF3F4F7))
    }
}
