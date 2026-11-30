import SwiftUI

extension View {
    /// The composers' header, the same as today's sheets: the glass × at the leading edge, where the post
    /// goes in the middle, and Post as a capsule at the trailing edge, both the system's 44 points tall.
    /// The content goes inside a NavigationStack.
    func composerHeader<Title: View>(post: String, canPost: Bool, working: Bool, canCancel: Bool,
                                     titleBackground: Visibility = .automatic,
                                     cancel: @escaping () -> Void, send: @escaping () -> Void,
                                     @ViewBuilder title: @escaping () -> Title) -> some View {
        navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", action: cancel)
                        .disabled(!canCancel)
                        .accessibilityIdentifier("composer-cancel")
                }
                ToolbarItem(placement: .principal) {
                    title()
                }
                .sharedBackgroundVisibility(titleBackground)
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: send) {
                        Text(post)
                            // The tint's own ink, which reads in dark too, and grey on plain glass while off.
                            .foregroundStyle(canPost ? TethysStyle.actionInk : TethysStyle.secondary)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(TethysStyle.action)
                    .disabled(!canPost)
                    .opacity(working ? 0.6 : 1) // layout-ok: dimmed while posting, as TethysPrimaryButton does
                    .accessibilityIdentifier("network-post")
                }
            }
    }
}

/// Where a post goes, in the composer's header: Farcaster's mark and its name.
struct ComposerTitle<Mark: View>: View {
    let name: String
    let label: String
    @ViewBuilder let mark: () -> Mark

    /// The mark beside the 17-point title, as on the canvas.
    static var markSize: CGFloat { 20 } // layout-ok: the mark beside the bar's 17-point title, as on the canvas

    var body: some View {
        HStack(spacing: TethysStyle.itemGap) {
            mark()
            Text(verbatim: name)
                .font(.headline)
                .foregroundStyle(TethysStyle.ink)
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityAddTraits(.isHeader)
    }
}
