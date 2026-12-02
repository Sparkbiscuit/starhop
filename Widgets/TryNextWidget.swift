import ImageIO
import SwiftUI
import WidgetKit

/// Try Next, small and medium (docs/design/widgets.md, Afternoon rulings, b): one untried pair from the
/// library that should mix, a new one each morning at 6am. The app writes up to seven into the App Group
/// (`TryNextWriter`); this only reads them. A tap opens Jot with both songs filled
/// (`starhop://jot?from=&into=`), as a Try Next row on the Song page does; saving is still the person's.
///
/// With no library it asks for songs and opens Add Songs; with every fitting pair already a transition it
/// says so and opens Jot. Night navy, the key and band colours only, no gold: the widget suggests, it
/// doesn't act. Tinted and clear, the art takes the system's treatment and the band word and the hop line
/// take the tint; the words carry the meaning either way.
struct TryNextWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: TryNextStore.kind, provider: TryNextTimeline()) { entry in
            TryNextView(entry: entry)
                .modifier(NightGround())
        }
        .configurationDisplayName(LocalizedStringResource("widget.tryNext.title"))
        .description(LocalizedStringResource("widget.tryNext.description"))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

/// One entry a day, at 6am local, stepping through the pairs; nothing moves in between. After the last of a
/// week's entries WidgetKit asks again, and the app asks too whenever it writes new pairs.
struct TryNextTimeline: TimelineProvider {
    struct Entry: TimelineEntry {
        let date: Date
        let state: TryNextSnapshot.State
        let pair: TryNextSnapshot.Pair?
    }

    func placeholder(in context: Context) -> Entry {
        Self.placeholderEntry
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? Self.placeholderEntry : Self.entry(on: .now, snapshot: Self.current))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let snapshot = Self.current
        var dates = [Date.now]
        if snapshot.state == .pairs, snapshot.pairs.count > 1 {
            for _ in 0..<7 {
                dates.append(TryNextSnapshot.nextRollover(after: dates[dates.count - 1]))
            }
        }
        let entries = dates.map { Self.entry(on: $0, snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: snapshot.pairs.count > 1 ? .atEnd : .never))
    }

    /// What the app last wrote; before it first writes, nothing to show but the way to songs.
    private static var current: TryNextSnapshot {
        TryNextStore.read() ?? TryNextSnapshot(state: .noLibrary, pairs: [])
    }

    private static func entry(on date: Date, snapshot: TryNextSnapshot) -> Entry {
        let pair = snapshot.pair(on: date)
        return Entry(date: date, state: pair == nil && snapshot.state == .pairs ? .allTried : snapshot.state, pair: pair)
    }

    /// The gallery's picture, with no art files: the key-colour tiles.
    private static var placeholderEntry: Entry {
        Entry(date: .now, state: .pairs, pair: TryNextSnapshot.placeholder.pairs.first)
    }
}

struct TryNextView: View {
    let entry: TryNextTimeline.Entry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        if let pair = entry.pair {
            Group {
                if family == .systemMedium {
                    TryNextMedium(pair: pair)
                } else {
                    TryNextSmall(pair: pair)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(Self.spoken(pair)))
            .widgetURL(pair.link.url)
        } else {
            TryNextEmpty(state: entry.state)
                .accessibilityElement(children: .combine)
                .widgetURL(TryNextEmpty.link(for: entry.state).url)
        }
    }

    /// "Try next, Ritual into Saving Up, Should work, 115 to 130 BPM (+13%), 2B to 2A".
    static func spoken(_ pair: TryNextSnapshot.Pair) -> String {
        let detail = [pair.bandWord, pair.reason].filter { !$0.isEmpty }.joined(separator: ", ")
        return String(format: String(localized: "widget.tryNext.spoken"), pair.from.title, pair.into.title, detail)
    }
}

// MARK: - Small

private struct TryNextSmall: View {
    let pair: TryNextSnapshot.Pair

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TryNextLabel()
            Spacer(minLength: 4)
            ZStack(alignment: .topLeading) {
                HopLine(from: pair.from.keyColor, into: pair.into.keyColor)
                    .frame(width: 40, height: 14)
                    .offset(x: 34, y: 20)
                SongArt(song: pair.from, size: 40)
                SongArt(song: pair.into, size: 40)
                    .offset(x: 76, y: 12)
            }
            .frame(width: 116, height: 52, alignment: .topLeading)
            Spacer(minLength: 4)
            Text(verbatim: pair.from.title)
                .font(TryNextType.title)
                .foregroundStyle(.white)
                .lineLimit(1)
            Text(verbatim: "\u{2192} " + pair.into.title)
                .font(TryNextType.title)
                .foregroundStyle(.white)
                .lineLimit(1)
            // The band alone ("Needs a trick"): the trick doesn't fit a small widget's line.
            BandWord(pair: pair, short: true)
                .lineLimit(1)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Medium

private struct TryNextMedium: View {
    let pair: TryNextSnapshot.Pair

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TryNextLabel()
            Spacer(minLength: 6)
            // Each song as wide as its words, the hop line taking what's left, so a short title leaves room
            // for a long one.
            HStack(spacing: 8) {
                SongSide(song: pair.from)
                    .layoutPriority(1)
                HopLine(from: pair.from.keyColor, into: pair.into.keyColor, level: true)
                    .frame(minWidth: 16, maxWidth: .infinity)
                    .frame(height: 14)
                SongSide(song: pair.into)
                    .layoutPriority(1)
            }
            Spacer(minLength: 6)
            reasonLine
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Keep as many leading clauses as the widget's line holds. A legacy reason is one indivisible line.
    ///
    /// No `ForEach` in the `ViewThatFits` (docs/lessons.md; `MixCheckReason` has the story): SwiftUI's async renderer can
    /// run a `ForEach`'s main-actor closure off the main thread while it lays out a `ViewThatFits`. Every candidate is
    /// made here in `body`, longest first and the band alone last, and chained into nested two-child `ViewThatFits`
    /// (`firstThatFits`), which take the first that fits as one over them all did.
    private var reasonLine: some View {
        let clauses = pair.reasonClauses ?? (pair.reason.isEmpty ? [] : [pair.reason])
        let candidates = clauses.indices.reversed().map { index -> AnyView in
            let detail = clauses.prefix(through: index).joined(separator: ", ")
            return AnyView(
                HStack(spacing: 0) {
                    BandWord.text(pair)
                    Text(verbatim: " \u{00B7} " + detail.prefix(1).uppercased() + detail.dropFirst())
                        .font(TryNextType.line)
                        .foregroundStyle(Color.ink2)
                }
                .fixedSize()
            )
        } + [AnyView(BandWord.text(pair).fixedSize())]
        return Self.firstThatFits(candidates[...])
    }

    /// The first candidate, with the rest behind it: a `ViewThatFits` of two takes the first where it fits and otherwise
    /// the second, so nested they take the first that fits and the last when none does.
    private static func firstThatFits(_ candidates: ArraySlice<AnyView>) -> AnyView {
        guard let first = candidates.first else { return AnyView(EmptyView()) }
        guard candidates.count > 1 else { return first }
        return AnyView(ViewThatFits(in: .horizontal) {
            first
            firstThatFits(candidates.dropFirst())
        })
    }
}

/// A song in the medium widget: 52pt art, then the title, the artist, and Booth's small key badge with the
/// BPM.
private struct SongSide: View {
    let song: TryNextSnapshot.Song

    var body: some View {
        HStack(spacing: 8) {
            SongArt(song: song, size: 52)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: song.title)
                    .font(TryNextType.title)
                    .foregroundStyle(.white)
                Text(verbatim: song.artist)
                    .font(TryNextType.detail)
                    .foregroundStyle(Color.ink2)
                HStack(spacing: 5) {
                    SmallKeyBadge(song: song)
                    if let bpm = song.bpm {
                        Text(verbatim: bpm)
                            .font(TryNextType.detail.monospacedDigit())
                            .foregroundStyle(Color.ink2)
                    }
                }
            }
            .lineLimit(1)
        }
    }
}

// MARK: - Empty

private struct TryNextEmpty: View {
    let state: TryNextSnapshot.State

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TryNextLabel()
            Text(LocalizedStringResource(Self.words(for: state)))
                .font(TryNextType.title.weight(.regular))
                .foregroundStyle(Color.ink2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The words under the label, by state.
    static func words(for state: TryNextSnapshot.State) -> String.LocalizationValue {
        switch state {
        case .allTried: "widget.tryNext.allTried"
        case .reading: "widget.tryNext.reading"
        case .noLibrary, .pairs: "widget.tryNext.empty"
        }
    }

    /// Where a tap goes: Jot when every pair is tried, the Star Map (where the reading shows) while the songs
    /// are read, Add Songs with no library.
    static func link(for state: TryNextSnapshot.State) -> StarhopLink {
        switch state {
        case .allTried: .jot
        case .reading: .map
        case .noLibrary, .pairs: .addSongs
        }
    }
}

// MARK: - Parts

/// "TRY NEXT": 11pt semibold, in capitals with a little tracking, `ink2`.
private struct TryNextLabel: View {
    var body: some View {
        Text(LocalizedStringResource("widget.tryNext.label"))
            .font(.system(size: 11, weight: .semibold))
            .textCase(.uppercase)
            .tracking(11 * 0.08)
            .foregroundStyle(Color.ink2)
            .lineLimit(1)
    }
}

/// The band's words in its colour: green for Should work, amber for Needs a trick and Worth a try. Tinted,
/// the tint.
private struct BandWord: View {
    let pair: TryNextSnapshot.Pair
    /// The band without its trick.
    var short = false

    var body: some View {
        Self.text(pair, short: short)
    }

    /// The word itself, for a line that's built whole in its caller's `body` (`TryNextMedium.reasonLine`).
    static func text(_ pair: TryNextSnapshot.Pair, short: Bool = false) -> some View {
        Text(verbatim: short ? band(pair.band) : pair.bandWord)
            .font(TryNextType.line.weight(.semibold))
            .foregroundStyle(pair.band == .shouldWork ? Color.bandGood : Color.bandTrick)
            .widgetAccentable()
    }

    private static func band(_ band: TryNextSnapshot.Band) -> String {
        switch band {
        case .shouldWork: String(localized: "mixcheck.band.shouldWork")
        case .needsTrick: String(localized: "mixcheck.band.needsTrick")
        case .worthATry: String(localized: "mixcheck.band.worthATry")
        }
    }
}

/// The hop between the two songs, untried: a 2pt dashed line from A's key colour into B's, with the arrival
/// dot. Down to the right in the small widget, from one art to the other; level in the medium one. Tinted,
/// the tint.
private struct HopLine: View {
    let from: TryNextSnapshot.RGB?
    let into: TryNextSnapshot.RGB?
    var level = false

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let dot: CGFloat = 6
            let start = CGPoint(x: 0, y: level ? size.height / 2 : 0)
            let end = CGPoint(x: size.width - dot / 2, y: level ? size.height / 2 : size.height)
            ZStack(alignment: .topLeading) {
                Path { path in
                    path.move(to: start)
                    path.addLine(to: end)
                }
                .stroke(style, style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [4, 4]))
                Circle()
                    .fill(color(into))
                    .frame(width: dot, height: dot)
                    .position(end)
            }
        }
        .widgetAccentable()
        .accessibilityHidden(true)
    }

    private var style: AnyShapeStyle {
        guard renderingMode == .fullColor else { return AnyShapeStyle(Color.white) }
        return AnyShapeStyle(LinearGradient(colors: [color(from), color(into)], startPoint: .leading, endPoint: .trailing))
    }

    private func color(_ rgb: TryNextSnapshot.RGB?) -> Color {
        guard renderingMode == .fullColor else { return .white }
        return rgb.map(Color.init) ?? .ink3
    }
}

/// A song's art from the group, or the key-colour tile with the song's star when it has none (as the app's
/// placeholder draws it). Tinted and clear, the art is desaturated and tinted, the system's treatment for
/// pictures (left alone it came out a flat white square), and the tile is a faint square under the star.
private struct SongArt: View {
    let song: TryNextSnapshot.Song
    let size: CGFloat

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Group {
            if let image = song.art.flatMap(TryNextStore.artURL).flatMap(Self.load) {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .widgetAccentedRenderingMode(.accentedDesaturated)
                    .aspectRatio(contentMode: .fill)
            } else {
                let tint = renderingMode == .fullColor ? song.keyColor.map(Color.init) ?? .ink3 : .white
                ZStack {
                    if renderingMode == .fullColor { Color.surface2 }
                    LinearGradient(colors: [tint.opacity(renderingMode == .fullColor ? 0.55 : 0.2), tint.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    // The song's star, as the app's placeholder draws it (ArtworkStar).
                    ArtworkStar(color: starColor, code: song.key, size: size)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
        .accessibilityHidden(true)
    }

    /// The star's colour: the key's B colour on dark ("8A" draws 8B's, from `KeyPalette`, which the extension
    /// compiles on iOS and the Mac), white when the system tints the widget, and nil with no key or one that
    /// doesn't read (the star in `ink2`).
    private var starColor: Color? {
        guard let code = song.key, let letter = code.last, letter == "A" || letter == "B",
              let number = Int(code.dropLast()), (1...12).contains(number) else { return nil }
        guard renderingMode == .fullColor else { return .white }
        let srgb = KeyPalette.color(camelotNumber: number, b: true, scheme: .dark)
        return Color(.sRGB, red: srgb.red, green: srgb.green, blue: srgb.blue)
    }

    private static func load(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }
}

/// Booth's small key badge: the Camelot code in its colour on a fill of it, with a stroke; an outline when
/// the key isn't known.
private struct SmallKeyBadge: View {
    let song: TryNextSnapshot.Song

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        if let key = song.key {
            let color = song.keyColor.map(Color.init) ?? .ink2
            // KeyBadge's face, SF Pro with monospaced digits, as the BPM beside it: SF Mono's slashed zero
            // read as another face (Booth round 3's gate).
            Text(verbatim: key)
                .font(.system(size: 11, weight: .semibold).monospacedDigit())
                .foregroundStyle(color)
                .fixedSize()
                .padding(.horizontal, 5)
                .frame(minWidth: 30)
                .frame(height: 18)
                .background(color.opacity(0.16), in: shape)
                .overlay(shape.strokeBorder(color.opacity(0.35), lineWidth: 1))
        } else {
            Color.clear
                .frame(width: 30, height: 18)
                .overlay(shape.strokeBorder(Color.ink3, style: StrokeStyle(lineWidth: 1, dash: [2, 2])))
        }
    }
}

private enum TryNextType {
    /// Titles and the empty states' words: 15pt semibold.
    static let title = Font.system(size: 15, weight: .semibold)
    /// The artist and the BPM: 13pt.
    static let detail = Font.system(size: 13)
    /// The band word and the reason: 13pt.
    static let line = Font.system(size: 13)
}

extension Color {
    init(_ rgb: TryNextSnapshot.RGB) {
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}
