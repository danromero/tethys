import SwiftUI

/// Farcaster's own mark, on the feed's top bar and in the composer's header.
struct FarcasterMark: View {
    var size = TethysStyle.avatarSize

    var body: some View {
        // In full color in a toolbar button too, where the system would draw it as a template.
        Image("Farcaster")
            .renderingMode(.original)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .clipShape(.rect(cornerRadius: size * TethysStyle.markRadiusRatio, style: .continuous))
            .accessibilityHidden(true)
    }
}
