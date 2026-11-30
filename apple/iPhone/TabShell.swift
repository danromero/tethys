import SwiftUI

// The parts the feed and Settings share. The top bar is the system's. The feed's top bar holds
// Farcaster's mark, which opens Settings. Compose is a glass circle at the bottom right.

/// The composer opens by zooming out of Compose: the button is the source, the sheet the target.
enum ComposeZoom {
    static let id = "compose"
}

/// The feed's top bar: Farcaster's mark in the system's round glass button at the leading edge, which
/// opens Settings. The title is the screen's own `navigationTitle`, inline and centered.
struct FeedBar<Mark: View>: ToolbarContent {
    /// The name, which a long press on the mark shows at the largest text sizes.
    let name: String
    /// What VoiceOver reads for the mark, such as "Farcaster. Settings".
    let label: String
    let openSettings: () -> Void
    @ViewBuilder let mark: () -> Mark

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            // The mark sits in the bar's glass like a glyph, so the system sizes the button around it.
            Button(action: openSettings) {
                mark()
                    .frame(width: TethysStyle.toolbarMark, height: TethysStyle.toolbarMark)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityHint("Opens Settings")
            .accessibilityIdentifier("settings")
            // Without this, the large content viewer shows the mark's letter.
            .accessibilityShowsLargeContentViewer { Text(verbatim: name) }
        }
    }
}

/// Compose: a glass circle at the bottom right, the tab bar's height on its bottom edge, as Photos sets
/// Search beside its tab bar. The composer zooms out of it.
struct ComposeButton: View {
    let zoom: Namespace.ID
    let action: () -> Void

    var body: some View {
        // Fills the screen without taking touches, so the circle can sit from the screen's own edges as the tab bar does.
        ZStack(alignment: .bottomTrailing) {
            Color.clear.allowsHitTesting(false)
            Button {
                Platform.haptic(.tap)
                action()
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(TethysStyle.composeGlyph)
                    .foregroundStyle(TethysStyle.ink)
                    .frame(width: TethysStyle.tabBarHeight, height: TethysStyle.tabBarHeight)
                    .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .circle)
            .matchedTransitionSource(id: ComposeZoom.id, in: zoom)
            .accessibilityLabel("Compose")
            .accessibilityIdentifier("compose")
            // Its name under the glyph, as the tabs show theirs.
            .accessibilityShowsLargeContentViewer { Label("Compose", systemImage: "square.and.pencil") }
            .padding(.trailing, TethysStyle.tabBarInset)
            .padding(.bottom, TethysStyle.tabBarInset)
        }
        .ignoresSafeArea(.container)
    }
}

/// Settings as a sheet from the network menu, with its own navigation and Done.
struct SettingsSheet<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder let content: () -> Content

    var body: some View {
        content()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
    }
}

/// The first row of Settings: your picture where avatars sit, your name on the text column, and where
/// you are under it, so a network can't pass for another.
struct IdentityRow<Lead: View>: View {
    let title: String
    let meta: String
    @ViewBuilder let lead: () -> Lead

    var body: some View {
        HStack(spacing: TethysStyle.avatarGap) {
            lead()
                .frame(width: TethysStyle.avatarSize, height: TethysStyle.avatarSize)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: title)
                    .font(TethysStyle.bodyStrong)
                    .lineLimit(1)
                Text(verbatim: meta)
                    .font(TethysStyle.meta)
                    .foregroundStyle(TethysStyle.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(TethysStyle.ink)
        .padding(.horizontal, TethysStyle.gutter)
        .padding(.vertical, TethysStyle.rowPadding)
        .accessibilityElement(children: .combine)
    }
}

/// How a toast comes and goes: it fades in while rising a little into place, and fades out the same
/// way, sinking back, in less time. With Reduce Motion it only fades.
private struct ToastPresence: ViewModifier {
    let shown: Bool
    /// The edge it comes from: the bottom for the Farcaster feed's, the top for a network's.
    let edge: VerticalEdge
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .scaleEffect(shown || reduceMotion ? 1 : TethysStyle.toastScale, anchor: edge == .top ? .top : .bottom)
            .offset(y: shown || reduceMotion ? 0 : (edge == .top ? -TethysStyle.itemGap : TethysStyle.itemGap))
            .accessibilityHidden(!shown)
            // Quick in, quicker out.
            .animation(shown ? .snappy(duration: 0.28) : .easeOut(duration: 0.18), value: shown)
    }
}

extension View {
    func toastPresence(_ shown: Bool, from edge: VerticalEdge = .bottom) -> some View { modifier(ToastPresence(shown: shown, edge: edge)) }
}

extension AnyTransition {
    /// A toast's first appearance, which matches `toastPresence`.
    static var toast: AnyTransition { toast(from: .bottom) }

    static func toast(from edge: VerticalEdge) -> AnyTransition {
        .opacity.combined(with: .scale(scale: TethysStyle.toastScale, anchor: edge == .top ? .top : .bottom))
            .combined(with: .offset(y: edge == .top ? -TethysStyle.itemGap : TethysStyle.itemGap))
    }
}

/// A row in Settings: a glyph where avatars sit, its name on the text column, then a value and a
/// chevron or another symbol. At large text sizes the name wraps and the row grows.
struct SettingsRow: View {
    let symbol: String
    let title: String
    var value: String? = nil
    /// Nil leaves the trailing symbol out, for a row that acts in place.
    var trailing: String? = "chevron.right"
    var color = TethysStyle.ink
    /// The ink for a choice's check; secondary for a chevron or an arrow.
    var trailingColor = TethysStyle.secondary

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // One line centers on the row. At the largest sizes the name can wrap, so the glyph, value and
        // chevron sit on its first line instead.
        HStack(alignment: typeSize.isAccessibilitySize ? .firstTextBaseline : .center, spacing: TethysStyle.avatarGap) {
            Image(systemName: symbol)
                .font(TethysStyle.rowGlyph)
                .frame(width: TethysStyle.avatarSize, height: TethysStyle.avatarSize)
                .accessibilityHidden(true)
            Text(title)
                .font(TethysStyle.body)
                .fixedSize(horizontal: false, vertical: true)
                // Only a wrapped name reaches this padding, as on the identity row; one line sits inside the row's height.
                .padding(.vertical, TethysStyle.rowPadding)
            Spacer(minLength: TethysStyle.itemGap)
            if let value {
                Text(value)
                    .font(TethysStyle.meta)
                    .foregroundStyle(TethysStyle.secondary)
                    .lineLimit(1)
            }
            if let trailing {
                Image(systemName: trailing)
                    .font(TethysStyle.metaStrong)
                    .foregroundStyle(trailingColor)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(color)
        .padding(.horizontal, TethysStyle.gutter)
        .frame(minHeight: TethysStyle.listRowHeight)
        .contentShape(.rect)
    }
}

/// The rule between rows that have a glyph or a mark: from the text column to the gutter.
struct TextColumnDivider: View {
    var body: some View {
        TethysDivider(inset: TethysStyle.gutter)
            .padding(.leading, TethysStyle.textColumn - TethysStyle.gutter)
    }
}

// MARK: The home bar's strip

extension EnvironmentValues {
    /// The strip at the bottom of the screen where the home bar's swipe starts: the window's own bottom
    /// inset, without the tab bar or the keyboard. Zero on an iPhone with a Home button.
    @Entry var homeBarHeight: CGFloat = 0
}

extension View {
    /// Measures the home bar's strip for `homeBarGuard`. Goes on the window's root view.
    func measuresHomeBar() -> some View { modifier(HomeBarMeasure()) }

    /// The feeds scroll under the home bar, so a swipe there to switch apps began on whatever row was
    /// under it, and that row's tap went through: the post opened behind you, there when you came back
    /// (November 24, 2026). Taps in the strip now go nowhere, except on the tab bar and Compose. Goes on a
    /// tab's stack.
    func homeBarGuard() -> some View { modifier(HomeBarGuard()) }
}

private struct HomeBarMeasure: ViewModifier {
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .background {
                // Under the keyboard too, so its inset isn't counted while typing.
                Color.clear
                    .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { height = $0 }
                    .ignoresSafeArea(.keyboard)
            }
            .environment(\.homeBarHeight, height)
    }
}

private struct HomeBarGuard: ViewModifier {
    @Environment(\.homeBarHeight) private var height

    func body(content: Content) -> some View {
        content.overlay {
            Color.clear
                .frame(height: height)
                // Catches the touch, so the row under it never gets it. No gesture of its own: with a tap
                // gesture it also took the taps on the tab bar's lower edge.
                .contentShape(.rect)
                .frame(maxHeight: .infinity, alignment: .bottom)
                // Down to the screen's edge, and behind the keyboard while it's up.
                .ignoresSafeArea(edges: .bottom)
                .accessibilityHidden(true)
        }
    }
}
