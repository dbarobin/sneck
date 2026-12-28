import SneckCore
import SwiftUI

/// The illustration of a switch, from Assets.xcassets/Switches.
struct SwitchIcon: View {
    let descriptor: SwitchDescriptor
    var size: CGFloat = 32

    var body: some View {
        Image("Switches/\(descriptor.id.rawValue)")
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
