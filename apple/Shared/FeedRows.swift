import ImageIO
import SwiftUI

/// A cast's age, which ticks while the feed stays open so a new post doesn't read Now for minutes.
/// On a Mac, resting the pointer on it shows the full date in its place.
private struct CastTime: View {
    let cast: FeedCast
    #if os(macOS)
    @State private var hovering = false
    #endif

    private var fullDate: String { cast.date.formatted(date: .abbreviated, time: .shortened) }

    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(label(at: context.date))
                .font(TethysStyle.body)
                .foregroundStyle(TethysStyle.secondary)
                .fixedSize()
                .accessibilityLabel(fullDate)
        }
        #if os(macOS)
        .onHover { hovering = $0 }
        #endif
    }

    private func label(at now: Date) -> String {
        #if os(macOS)
        if hovering { return fullDate }
        #endif
        return cast.shortAge(at: now)
    }
}

/// A cast's text, built from plain text so nothing in a cast is read as Markdown.
private struct CastBodyText: View {
    let text: String

    var body: some View {
        #if os(macOS)
        styled(Self.markedText(FeedCast.linkedText(text)))
            .modifier(CastLinkHotspots())
        #else
        styled(Text(FeedCast.linkedText(text)))
        #endif
    }

    private func styled(_ text: Text) -> some View {
        text
            .font(TethysStyle.body)
            .lineSpacing(TethysStyle.bodyLineSpacing)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.disabled)
    }

    #if os(macOS)
    /// Rebuilds the text piece by piece so each link can be found again once the text is laid out.
    private static func markedText(_ linked: AttributedString) -> Text {
        var result = Text(verbatim: "")
        for run in linked.runs {
            var piece = Text(AttributedString(linked[run.range]))
            if let url = run.link { piece = piece.customAttribute(CastLinkAttribute(url: url)) }
            result = Text("\(result)\(piece)")
        }
        return result
    }
    #endif
}

#if os(macOS)
private struct CastLinkAttribute: TextAttribute {
    let url: URL
}

/// SwiftUI gives text links no pointing-hand cursor on a Mac, so an invisible area over each piece
/// of a link shows the hand and opens the link.
private struct CastLinkHotspots: ViewModifier {
    @Environment(\.openURL) private var openURL

    private struct Hotspot: Identifiable {
        let id: Int
        let url: URL
        let rect: CGRect
    }

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(Text.LayoutKey.self) { layouts in
            GeometryReader { proxy in
                ForEach(hotspots(in: layouts, proxy: proxy)) { spot in
                    // A button, so the link can be reached from the keyboard and by VoiceOver.
                    Button { openURL(spot.url) } label: {
                        Color.clear.contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .frame(width: spot.rect.width, height: spot.rect.height)
                    .position(x: spot.rect.midX, y: spot.rect.midY)
                    .pointerStyle(.link)
                    .accessibilityLabel("Open \(FeedCast.label(for: spot.url))")
                }
            }
        }
    }

    private func hotspots(in layouts: Text.LayoutKey.Value, proxy: GeometryProxy) -> [Hotspot] {
        var found: [Hotspot] = []
        for anchored in layouts {
            let origin = proxy[anchored.origin]
            for line in anchored.layout {
                for run in line {
                    guard let attribute = run[CastLinkAttribute.self] else { continue }
                    let rect = run.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y)
                    found.append(Hotspot(id: found.count, url: attribute.url, rect: rect))
                }
            }
        }
        return found
    }
}
#endif

/// What a picture's load task waits on: its link, and for one that failed, the feed reads since.
struct PictureTry: Hashable {
    let url: URL?
    let round: Int
}

/// The author's picture, or their initials until it loads or when there isn't one.
struct CastAvatar: View {
    let url: URL?
    let handle: String
    var background = TethysStyle.quiet
    var size = TethysStyle.avatarSize
    /// Letters shown without a picture: one fits a small face, such as a quoted post's.
    var initials = 2
    @Environment(\.displayScale) private var displayScale
    /// The picture loaded, with the link it came from. A face that's kept while its link changes shows
    /// the new person, not the last one loaded.
    @State private var loaded: (url: URL, image: CGImage)?
    @State private var failed = false

    private static let maxPixels = 128

    var body: some View {
        let image = loaded.flatMap { $0.url == url ? $0.image : nil }
            ?? url.flatMap { CastImages.cached($0, maxPixels: Self.maxPixels) }
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                Text(String(handle.filter(\.isLetter).prefix(initials)).uppercased())
                    .font(TethysStyle.metaStrong)
                    .foregroundStyle(TethysStyle.secondary)
                    // The circle doesn't grow with Dynamic Type, so neither do its initials.
                    .dynamicTypeSize(...DynamicTypeSize.large)
            }
        }
        .frame(width: size, height: size)
        .background(background)
        .clipShape(.circle)
        .overlay { Circle().strokeBorder(TethysStyle.avatarRing, lineWidth: 1 / displayScale) }
        // One that failed tries again after the next feed read.
        .task(id: PictureTry(url: url, round: failed ? CastImages.retryRound : 0)) {
            guard let url, image == nil else { return }
            let picture = await CastImages.load(url, maxPixels: Self.maxPixels)
            loaded = picture.map { (url, $0) }
            failed = picture == nil
        }
    }
}

/// A picture attached to a cast. Tapping it on iPhone opens the cast's pictures full screen.
/// Clicking it on a Mac opens the full image in the browser.
struct CastPicture: View {
    /// How a picture takes its place.
    enum Layout {
        /// The Mac's: the column's width at its own shape, up to 4:5, shown whole inside that.
        case whole
        /// iPhone, one picture in a post: whole at its own shape, the column's width or narrower so it's
        /// no taller than `singlePictureHeight`, cropped past 1:2.
        case column
        /// iPhone, one of several in a row that swipes: the row's height, 3:4 to 1:1, cropped past that.
        case row
    }

    let url: URL
    /// Width over height, when the post said, so the picture takes its shape before it loads.
    var ratio: CGFloat? = nil
    var layout = Layout.whole
    /// Opens the picture viewer, on iPhone.
    var open: () -> Void = {}
    @State private var loaded: CGImage?
    @State private var failed = false

    private static let placeholderRatio: CGFloat = 4 / 3
    /// The tallest a picture's box gets on a Mac. A taller picture is shown whole inside it.
    private static let tallestRatio: CGFloat = 4 / 5

    private var maxPixels: Int {
        #if os(iOS)
        // A post with several pictures can have ten, so each is kept at the row's size.
        if layout == .row { return CastImages.rowPicturePixels(ratio: ratio) }
        #endif
        return CastImages.feedPicturePixels
    }

    var body: some View {
        let image = loaded ?? CastImages.cached(url, maxPixels: maxPixels)
        opener { box(image) }
            .buttonStyle(.plain)
            #if os(macOS)
            .pointerStyle(.link)
            #endif
            .accessibilityLabel("Open image")
        // One that failed tries again after the next feed read.
        .task(id: PictureTry(url: url, round: failed ? CastImages.retryRound : 0)) {
            guard image == nil else { return }
            loaded = await CastImages.load(url, maxPixels: maxPixels)
            failed = loaded == nil
        }
    }

    @ViewBuilder private func box(_ image: CGImage?) -> some View {
        let shape = image.map { CGFloat($0.width) / CGFloat(max($0.height, 1)) } ?? ratio
        switch layout {
        case .whole, .column:
            if failed && image == nil {
                Text("Image unavailable")
                    .font(TethysStyle.meta)
                    .foregroundStyle(TethysStyle.secondary)
                    .underline()
            } else if layout == .whole {
                TethysStyle.quiet
                    .aspectRatio(max(shape ?? Self.placeholderRatio, Self.tallestRatio), contentMode: .fit)
                    .overlay { picture(image, fill: false) }
                    .clipShape(.rect(cornerRadius: TethysStyle.cardRadius, style: .continuous))
                    .contentShape(.rect)
            } else {
                #if os(iOS)
                let kept = max(shape ?? Self.placeholderRatio, TethysStyle.singlePictureTallest)
                TethysStyle.quiet
                    .aspectRatio(kept, contentMode: .fit)
                    .overlay { picture(image, fill: true) }
                    .clipShape(.rect(cornerRadius: TethysStyle.cardRadius, style: .continuous))
                    .contentShape(.rect)
                    .frame(maxWidth: (TethysStyle.singlePictureHeight * kept).rounded())
                #endif
            }
        case .row:
            #if os(iOS)
            let height = TethysStyle.pictureRowHeight
            let kept = min(max(shape ?? TethysStyle.pictureRowTallest, TethysStyle.pictureRowTallest), TethysStyle.pictureRowWidest)
            TethysStyle.quiet
                .frame(width: (height * kept).rounded(), height: height)
                .overlay {
                    if failed && image == nil {
                        Text("Image unavailable")
                            .font(TethysStyle.meta)
                            .foregroundStyle(TethysStyle.secondary)
                    } else {
                        picture(image, fill: true)
                    }
                }
                .clipShape(.rect(cornerRadius: TethysStyle.cardRadius, style: .continuous))
                .contentShape(.rect)
            #else
            EmptyView()
            #endif
        }
    }

    @ViewBuilder private func picture(_ image: CGImage?, fill: Bool) -> some View {
        if let image {
            Image(decorative: image, scale: 1)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: fill ? .fill : .fit)
        }
    }

    @ViewBuilder private func opener<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        #if os(iOS)
        Button(action: open, label: label)
        #else
        Link(destination: url, label: label)
        #endif
    }
}

/// The column beside an avatar, as a feed's row and the composer have it. Its top is the avatar's row's
/// top, so a row in it can tell when it's beside the avatar (`pastColumn`).
enum AvatarColumn {
    static let name = "avatar-column"
}

extension View {
    /// Marks the column beside an avatar, for `pastColumn`.
    func avatarColumn() -> some View {
        coordinateSpace(.named(AvatarColumn.name))
    }
}

#if os(iOS)
/// A post's pictures as a feed shows them, as on X: one shows whole at its own shape, at the column's
/// leading edge, and two or more sit in a row that swipes. Tapping one opens them all in the picture viewer,
/// which zooms back into it.
struct CastPictures: View {
    let pictures: [FeedCast.Picture]
    /// Where a row of two or more starts: the text column in a feed, the gutter in an opened post.
    var leading = TethysStyle.textColumn
    /// In a feed, beside the avatar's column (`avatarColumn`), which a row mustn't swipe over.
    var besideAvatar = false

    @State private var viewing = false
    /// The picture showing in the viewer, which it zooms back into when it closes.
    @State private var shown = 0
    @Namespace private var zoom

    var body: some View {
        Group {
            if pictures.count == 1, let only = pictures.first {
                CastPicture(url: only.url, ratio: only.ratio, layout: .column) { open(0) }
                    .matchedTransitionSource(id: 0, in: zoom) {
                        $0.clipShape(RoundedRectangle(cornerRadius: TethysStyle.cardRadius, style: .continuous))
                    }
                    // One narrowed to its height sits at the text's edge, and only it opens the viewer.
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if pictures.count > 1 {
                CastPictureRow(pictures: pictures, shown: shown, zoom: zoom, leading: leading,
                               besideAvatar: besideAvatar, open: open)
            }
        }
        .fullScreenCover(isPresented: $viewing) {
            PictureViewer(urls: pictures.map(\.url), index: $shown)
                .navigationTransition(.zoom(sourceID: shown, in: zoom))
        }
    }

    private func open(_ index: Int) {
        shown = index
        viewing = true
    }
}

/// Two or more pictures in one row that swipes sideways, as on X: from the text column off the
/// screen's edge, under the avatar's column once swiped. Each picture stops on the text column, and
/// the last one at the gutter.
private struct CastPictureRow: View {
    let pictures: [FeedCast.Picture]
    /// The picture showing in the viewer. The row follows it, so closing the viewer zooms back into a
    /// picture that's on screen.
    let shown: Int
    let zoom: Namespace.ID
    /// Where the first picture starts: the text column in a feed, the gutter in an opened post.
    var leading = TethysStyle.textColumn
    /// In a feed, beside the avatar's column (`avatarColumn`), which the row mustn't swipe over.
    var besideAvatar = false
    let open: (Int) -> Void
    @State private var position = ScrollPosition(idType: Int.self)

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: TethysStyle.itemGap) {
                ForEach(pictures.indices, id: \.self) { index in
                    CastPicture(url: pictures[index].url, ratio: pictures[index].ratio, layout: .row) { open(index) }
                        .matchedTransitionSource(id: index, in: zoom) {
                            $0.clipShape(RoundedRectangle(cornerRadius: TethysStyle.cardRadius, style: .continuous))
                        }
                        .accessibilityLabel("Open image \(index + 1) of \(pictures.count)")
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition($position)
        .frame(height: TethysStyle.pictureRowHeight)
        .pastColumn(leading, clearingAvatar: besideAvatar)
        .onChange(of: shown) { _, index in position.scrollTo(id: index) }
    }
}

extension View {
    /// A sideways row that swipes past its column to both edges of the screen: `leading` past its
    /// leading edge, and the gutter past its trailing one. Content starts on the column. When
    /// `clearingAvatar`, while the row's top is beside the avatar (`avatarColumn`), as under a post with
    /// no text, it keeps to the column instead of swiping over the picture.
    func pastColumn(_ leading: CGFloat, clearingAvatar: Bool = false) -> some View {
        modifier(PastColumn(leading: leading, clearingAvatar: clearingAvatar))
    }
}

private struct PastColumn: ViewModifier {
    let leading: CGFloat
    let clearingAvatar: Bool
    @State private var besideAvatar = false

    func body(content: Content) -> some View {
        // Out of the avatar's way, the row keeps to its column, so a tap there still reaches the avatar.
        let reach = clearingAvatar && besideAvatar ? 0 : leading
        content
            .contentMargins(.leading, reach, for: .scrollContent)
            .contentMargins(.trailing, TethysStyle.gutter, for: .scrollContent)
            .padding(.leading, -reach)
            .padding(.trailing, -TethysStyle.gutter)
            // Only the reach changes, which doesn't move the row's top, so this settles in one pass.
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.frame(in: .named(AvatarColumn.name)).minY < TethysStyle.avatarTopInset + TethysStyle.avatarSize
            } action: { besideAvatar = $0 }
    }
}
#endif

/// A quoted cast, in a quiet card as a link's is: the name and text at 13, in the quiet color.
struct QuoteCard: View {
    let quote: FeedCast.Quote
    var highlighted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) { // layout-ok: a name and its lines read as one
            Text(verbatim: quote.handle)
                .font(TethysStyle.metaStrong)
            Text(verbatim: quote.text)
                .font(TethysStyle.meta)
                .lineLimit(8)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(TethysStyle.secondary)
        .padding(TethysStyle.groupGap)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(highlighted ? TethysStyle.paper : TethysStyle.quiet)
        .clipShape(.rect(cornerRadius: TethysStyle.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct CastRow: View {
    let cast: FeedCast
    let handle: String
    /// While the row's menu is open.
    var highlighted = false

    /// On a Mac the links inside a cast's text are separate controls, which combining would hide.
    private var hasTextLinks: Bool {
        #if os(macOS)
        FeedCast.linkedText(cast.text).runs.contains { $0.link != nil }
        #else
        false
        #endif
    }

    var body: some View {
        let links = cast.webLinks
        listLayout
            .padding(.horizontal, TethysStyle.gutter)
            .padding(.vertical, TethysStyle.rowPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            // The long-press preview lifts the row off the feed, so it carries the feed's paper with it.
            .background(highlighted ? TethysStyle.quiet : TethysStyle.paper)
            .contentShape(.rect)
            .accessibilityElement(children: links.isEmpty && cast.pictures.isEmpty && !hasTextLinks ? .combine : .contain)
    }

    /// A feed's row: the picture on the gutter, and everything else in the text column beside it.
    private var listLayout: some View {
        HStack(alignment: .top, spacing: TethysStyle.avatarGap) {
            CastAvatar(url: cast.avatarURL, handle: handle, background: highlighted ? TethysStyle.paper : TethysStyle.quiet)
                .accessibilityHidden(true)
                .padding(.top, TethysStyle.avatarTopInset)
            VStack(alignment: .leading, spacing: TethysStyle.castGap) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: handle).font(TethysStyle.bodyStrong)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    CastTime(cast: cast)
                }
                content
            }
            .avatarColumn()
        }
    }

    /// The text, pictures, links, and quoted cast. Two or more pictures swipe from the text column, and
    /// not over the avatar.
    @ViewBuilder private var content: some View {
        let pictures = cast.pictures
        if !cast.text.isEmpty {
            CastBodyText(text: cast.text)
        }
        #if os(iOS)
        // 8 under the text, and the row's own padding under the pictures.
        if !pictures.isEmpty {
            CastPictures(pictures: pictures, leading: TethysStyle.textColumn, besideAvatar: true)
                .padding(.top, TethysStyle.castGap)
        }
        #else
        ForEach(pictures.indices, id: \.self) { index in
            CastPicture(url: pictures[index].url, ratio: pictures[index].ratio)
                .padding(.vertical, TethysStyle.castGap)
        }
        #endif
        ForEach(cast.webLinks, id: \.self) { url in
            Link(destination: url) {
                // Two lines always fit a host this short, and a longer one gets as many as it needs.
                Text(verbatim: FeedCast.label(for: url))
                    .font(TethysStyle.body)
                    .underline()
                    .lineLimit((url.host()?.count ?? 0) > 30 ? nil : 2)
                    .truncationMode(.tail)
            }
            .tint(TethysStyle.action)
            .foregroundStyle(TethysStyle.action)
            #if os(macOS)
            .pointerStyle(.link)
            #endif
        }
        if let quote = cast.quote {
            QuoteCard(quote: quote, highlighted: highlighted)
                .padding(.top, TethysStyle.castGap)
        }
    }
}

/// A label over a group of rows, such as Problems in Run Checks.
struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(TethysStyle.metaStrong)
            .foregroundStyle(TethysStyle.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, TethysStyle.gutter)
            .padding(.top, TethysStyle.gutter)
            .padding(.bottom, TethysStyle.castGap)
            .accessibilityAddTraits(.isHeader)
    }
}

#if os(macOS)
/// The Mac's round plus: lit from above, with one soft shadow under it. iPhone's Compose is the
/// system's prominent glass button in the top bar.
struct PlusFace: View {
    var body: some View {
        Image(systemName: "plus")
            .font(TethysStyle.plusGlyph)
            .foregroundStyle(TethysStyle.actionInk)
            .frame(width: TethysStyle.plusSize, height: TethysStyle.plusSize)
            .background(LinearGradient(colors: [TethysStyle.actionLit, TethysStyle.action], startPoint: .top, endPoint: .bottom), in: .circle)
            .overlay {
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.24), .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1)
            }
            .shadow(color: TethysStyle.floatShadow, radius: 12, y: 8) // layout-ok: the plus's shadow, as on the canvas
    }
}
#endif

/// Stays above the feed until the problem clears, because a feed that's quietly old looks like a quiet
/// day. Clicking or tapping it asks again. It uses the same columns as a cast row, with the mark where an avatar goes.
struct FeedProblemBanner: View {
    private let title: String
    private let detail: (Date) -> String
    let checking: Bool
    let retry: () -> Void

    init(problem: FeedModel.Problem, lastChecked: Date?, checking: Bool, retry: @escaping () -> Void) {
        title = Self.title(problem)
        detail = { Self.detail(problem, lastChecked: lastChecked, now: $0) }
        self.checking = checking
        self.retry = retry
    }

    var body: some View {
        Button(action: retry) {
            HStack(alignment: .top, spacing: TethysStyle.avatarGap) {
                Image(systemName: "exclamationmark")
                    .font(TethysStyle.markGlyph)
                    .foregroundStyle(TethysStyle.actionInk)
                    .frame(width: TethysStyle.avatarSize, height: TethysStyle.avatarSize)
                    .background(TethysStyle.action, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(TethysStyle.bodyStrong)
                        .foregroundStyle(TethysStyle.ink)
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        Text(checking ? "Checking…" : detail(context.date))
                            .font(TethysStyle.meta)
                            .foregroundStyle(TethysStyle.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, TethysStyle.gutter)
            .padding(.vertical, TethysStyle.rowPadding)
            .background(TethysStyle.quiet)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(checking)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Checks for new posts")
        .accessibilityIdentifier("feed-problem")
    }

    private static func title(_ problem: FeedModel.Problem) -> String {
        switch problem {
        case .paused: "Feed paused"
        case .unreachable: "Can’t reach the server"
        case .refused: "Feed stopped"
        }
    }

    private static func detail(_ problem: FeedModel.Problem, lastChecked: Date?, now: Date) -> String {
        let age = lastChecked.map { Self.age(now.timeIntervalSince($0)) }
        switch problem {
        case .paused:
            return (age.map { "Last updated \($0) ago. " } ?? "") + "New posts will appear when it’s back. \(Platform.pressVerb) to check."
        case .unreachable:
            return (age.map { "Showing posts from \($0) ago. " } ?? "") + "\(Platform.pressVerb) to try again."
        case .refused:
            let next = Connection.isSetByLaunch ? "\(Platform.pressVerb) to try again." : "Check Connection in Settings."
            return (age.map { "Showing posts from \($0) ago. " } ?? "") + "The server turned down the request. \(next)"
        }
    }

    static func age(_ seconds: TimeInterval) -> String {
        let minutes = max(1, Int(seconds / 60))
        if minutes < 60 { return "\(minutes) min" }
        if minutes < 1440 { return "\(minutes / 60) hr" }
        let days = minutes / 1440
        return days == 1 ? "1 day" : "\(days) days"
    }
}

struct CastDivider: View {
    var body: some View {
        TethysDivider(inset: TethysStyle.gutter)
    }
}

/// Sits above the newest cast seen on the last visit, when there are newer ones above it.
struct FeedMarker: View {
    var body: some View {
        Text("Left off here")
            .font(TethysStyle.metaStrong)
            .foregroundStyle(TethysStyle.action)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, TethysStyle.textColumn)
            .padding(.trailing, TethysStyle.gutter)
            .padding(.vertical, 8)
            .accessibilityIdentifier("feed-marker")
        CastDivider()
    }
}

/// A status line inside a list. It starts on the same column as cast text.
struct FeedMessage: View {
    let text: String
    var color = TethysStyle.secondary

    var body: some View {
        Text(text)
            .font(TethysStyle.meta)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, TethysStyle.textColumn)
            .padding(.trailing, TethysStyle.gutter)
            .padding(.vertical, TethysStyle.rowPadding)
    }
}

/// A brief confirmation, or why a post couldn't be confirmed.
struct PostToast {
    let id = UUID()
    let detail: String?
    var confirmation = "Sent"
    var title: String { detail == nil ? confirmation : "Post not confirmed" }
}

struct FeedToastView: View {
    let toast: PostToast

    var body: some View {
        HStack(alignment: .top, spacing: TethysStyle.toastGlyphGap) {
            Image(systemName: toast.detail == nil ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(TethysStyle.markGlyph)
                .frame(width: TethysStyle.toastGlyph, height: TethysStyle.toastGlyph)
                .foregroundStyle(toast.detail == nil ? TethysStyle.action : TethysStyle.danger)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: TethysStyle.castGap) {
                Text(toast.title)
                    .font(TethysStyle.bodyStrong)
                    .frame(minHeight: TethysStyle.toastGlyph, alignment: .leading)
                if let detail = toast.detail {
                    Text(detail)
                        .font(TethysStyle.meta)
                        .foregroundStyle(TethysStyle.secondary)
                }
            }
        }
        .padding(TethysStyle.toastPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TethysStyle.quiet, in: .rect(cornerRadius: TethysStyle.toastRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TethysStyle.toastRadius, style: .continuous).strokeBorder(TethysStyle.line)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("post-toast")
    }
}
