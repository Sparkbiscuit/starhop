import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

extension Font {
    /// Booth's type: SF Pro at a size `BoothMetrics` has already scaled with Dynamic Type. Every Booth text
    /// goes through here, so how Booth's fonts are made is decided in one place.
    static func booth(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: size, weight: weight, design: design)
    }
}

/// Booth's sizes (docs/design/booth.md, Type and colour): the iPhone's, the iPhone's in landscape at 0.82,
/// the iPad's and the Mac's, and the iPhone's at 1.25 for iPad portrait. Each is scaled with Dynamic Type
/// relative to `.title` (one `@ScaledMetric` factor), so Booth still follows the user's text size.
struct BoothMetrics {
    enum Size {
        /// iPhone portrait, and any window too narrow for two columns.
        case phone
        /// iPhone landscape: two columns, the type at 0.82 of portrait.
        case phoneLandscape
        /// iPad portrait: the iPhone's layout at 1.25 times.
        case padPortrait
        /// iPad landscape and the Mac window.
        case large
        /// An iPhone Duo half open on the table (docs/design/booth.md, Tabletop): the iPhone's sizes, with
        /// Now at 44 and Mixed In 96pt tall.
        case tabletop
    }

    let size: Size
    /// Dynamic Type's factor, 1 at the default size.
    let scale: CGFloat
    let increasedContrast: Bool

    /// The layout's own factor for what the type table doesn't list (the strip, the bar, the stars, the
    /// space between groups): 0.82 in iPhone landscape, 1.25 on iPad and the Mac.
    var factor: CGFloat {
        switch size {
        case .phone, .tabletop: 1
        case .phoneLandscape: 0.82
        case .padPortrait, .large: 1.25
        }
    }

    private func pick(_ phone: CGFloat, _ large: CGFloat, landscape: CGFloat) -> CGFloat {
        let base: CGFloat = switch size {
        case .phone, .tabletop: phone
        case .phoneLandscape: landscape
        case .padPortrait: phone * 1.25
        case .large: large
        }
        return (base * scale).rounded()
    }

    /// An iPhone length, at this layout's factor and the text size.
    func length(_ phone: CGFloat) -> CGFloat {
        (phone * factor * scale).rounded()
    }

    /// An iPhone length at this layout's factor, whatever the text size: the space between groups.
    func space(_ phone: CGFloat) -> CGFloat {
        (phone * factor).rounded()
    }

    var now: CGFloat { size == .tabletop ? (44 * scale).rounded() : pick(24, 30, landscape: 20) }
    var upNext: CGFloat { pick(32, 44, landscape: 27) }
    var cueUpNext: CGFloat { pick(40, 44, landscape: 33) }
    var cues: CGFloat { pick(28, 36, landscape: 24) }
    /// Up Next's how (technique, bars, rating) and its note.
    var note: CGFloat { pick(20, 26, landscape: 17) }
    var noteItalic: CGFloat { pick(19, 26, landscape: 16) }
    var nowArtist: CGFloat { pick(16, 20, landscape: 13) }
    var nextArtist: CGFloat { pick(17, 21, landscape: 14) }
    var cuePosition: CGFloat { pick(17, 21, landscape: 14) }
    var cueRemaining: CGFloat { pick(14, 18, landscape: 12) }
    var cueOut: CGFloat { pick(26, 32, landscape: 21) }
    var cueIn: CGFloat { pick(15, 19, landscape: 12) }
    var timeColumn: CGFloat { (70 * factor * min(scale, 1.55)).rounded() }
    var faderKey: CGFloat { pick(17, 21, landscape: 14) }
    var faderLegend: CGFloat { pick(15, 19, landscape: 13) }
    /// The short landscape controls leave room for the cue sheet (docs/design/booth.md, v3.1 gate).
    var faderTrackY: CGFloat { size == .phone ? 46 : 30 }
    var faderLegendOffset: CGFloat { size == .phoneLandscape ? 32 : 36 }
    var faderLegendSize: CGFloat { size == .phoneLandscape ? min(faderLegend, 16) : faderLegend }
    var faderHeight: CGFloat {
        size == .phoneLandscape ? 72 : max(96, faderTrackY + 42 + faderLegend / 2)
    }
    /// End and the clock keep their strip when the cue sheet takes the rest of the height.
    var shortMapMinimum: CGFloat { 44 }
    /// The cap starts 9pt into the field. Leave another 3pt so the cues clear it by 12pt.
    var shortCueClearance: CGFloat { 3 }
    /// The optional lines borrow room from the map when opened (docs/design/booth.md, v3.1 gate).
    var shortDetailsHeight: CGFloat { max(44, note * 2.5) }
    var upNextRatingWidth: CGFloat { note * (19.5 / 20) }
    var optionRatingWidth: CGFloat { 15 }
    var optionTitle: CGFloat { pick(23, 28, landscape: 20) }
    /// Could Work's titles are two smaller than Proven's, so a guess never looks like your own work.
    var predictedTitle: CGFloat { pick(21, 26, landscape: 18) }
    /// An option's key and BPM, in their fixed trailing columns.
    var facts: CGFloat { pick(18, 20, landscape: 15) }
    /// Now's and Up Next's key and BPM.
    var headFacts: CGFloat { size == .tabletop ? (20 * scale).rounded() : pick(17, 21, landscape: 14) }
    var label: CGFloat { pick(15, 16, landscape: 13) }
    var reason: CGFloat { pick(16, 19, landscape: 14) }
    /// Now's artists, and the titles in Booth's sheets.
    var secondary: CGFloat { pick(20, 24, landscape: 16) }
    /// Back and Request, as words with their glyphs.
    var barText: CGFloat { pick(20, 24, landscape: 17) }
    var controlsText: CGFloat { size == .phone ? (19 * scale).rounded() : barText }
    /// End, the clock and the path line.
    var small: CGFloat { pick(17, 20, landscape: 15) }

    /// The star column on the leading edge: every title starts at its edge.
    var gutter: CGFloat {
        let base: CGFloat = switch size {
        case .phone, .tabletop: 26
        case .phoneLandscape: 22
        case .padPortrait, .large: 32
        }
        return (base * min(scale, 1.4)).rounded()
    }

    /// A star's diameter: Now 11, Up Next 9, the options 7 on iPhone.
    func star(_ phone: CGFloat) -> CGFloat {
        phone * factor * min(scale, 1.4)
    }

    /// Hollow stars' stroke: 2pt with Increase Contrast.
    var hollowStroke: CGFloat { increasedContrast ? 2 : 1.5 }

    var margin: CGFloat {
        switch size {
        case .phone, .phoneLandscape, .tabletop: 16
        case .padPortrait: 28
        case .large: 40
        }
    }

    /// An option's least height: 56pt rows on iPhone, never under a 44pt target.
    func optionMinHeight(guess: Bool) -> CGFloat { max(44, length(size == .tabletop ? 60 : guess ? 58 : 50)) }
    /// Back and Request take 52pt in short landscape and use the 64pt base elsewhere. The target
    /// doesn't scale with Dynamic Type, so the bar still fits at AX5 (docs/design/booth.md, v3.1 gate).
    var barTarget: CGSize { CGSize(width: max(88, space(88)), height: size == .phoneLandscape ? 52 : max(56, space(64))) }
    /// Section labels go to `boothInk2` with Increase Contrast.
    var labelColor: Color { increasedContrast ? .boothInk2 : .ink3 }
}

/// A row of Booth's cue sheet (docs/design/booth.md, v3.1). Empty time cells keep every title aligned.
struct BoothCueRow<Time: View, Content: View>: View {
    let width: CGFloat
    var reservesEmptyTime = true
    @ViewBuilder let time: Time
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if reservesEmptyTime {
                HStack(alignment: .firstTextBaseline, spacing: 0) { time }
                    .frame(width: width, alignment: .leading)
            } else {
                time.frame(width: width, alignment: .leading)
            }
            content
        }
    }
}

/// The labels on the tabletop monitor (docs/design/booth.md, Tabletop).
struct BoothLabel: View {
    let text: LocalizedStringResource
    let metrics: BoothMetrics

    init(_ text: LocalizedStringResource, _ metrics: BoothMetrics) {
        self.text = text
        self.metrics = metrics
    }

    var body: some View {
        Text(text)
            .font(.booth(metrics.label, weight: .semibold))
            .foregroundStyle(metrics.labelColor)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A song's star, as the Star Map draws it (docs/design/booth.md, The look): a dot in its key colour.
/// Hollow for a guess (the map's "not tried yet"), and with the selection ring for Now (or the option the
/// Mac's arrow keys are on). The tabletop's pick, which keeps its place among the options, wears the ring in
/// its key colour instead (`keyRing`; booth.md, Booth round 2's gate, 1). No key is `ink3`.
struct BoothStar: View {
    let key: MusicalKey?
    let diameter: CGFloat
    var hollow = false
    var ringed = false
    /// The ring in the star's key colour, not `boothInk`: Up Next among the tabletop's options.
    var keyRing = false
    var stroke: CGFloat = 1.5
    var ringDiameter: CGFloat? = nil

    var body: some View {
        let color = key.map { KeyPalette.color($0, scheme: .dark) } ?? Color.ink3
        ZStack {
            if ringed || keyRing {
                Circle()
                    .stroke(keyRing ? color : Color.boothInk, lineWidth: keyRing ? max(1.5, stroke) : 1.5)
                    .frame(width: ringDiameter ?? diameter * 1.9, height: ringDiameter ?? diameter * 1.9)
            }
            if hollow {
                Circle()
                    .strokeBorder(color, lineWidth: stroke)
                    .frame(width: diameter, height: diameter)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: diameter, height: diameter)
            }
        }
        .frame(width: diameter * 2, height: diameter * 2)
        .accessibilityHidden(true)
    }
}

/// A line led by its star in the gutter: the star sits on the first line's capitals, and the content starts
/// at the gutter's edge, so Now, Up Next and the options share one left line. With no star the gutter is
/// left empty.
struct BoothGutterRow<Content: View>: View {
    let star: BoothStar?
    let gutter: CGFloat
    /// The first line's font size, to sit the star on its capitals.
    let lineSize: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        // SF Pro's capitals are about 0.7 of the size: the star's centre at half their height.
        let lift = lineSize * 0.35
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ZStack {
                if let star { star }
            }
            // Every star's centre at 30% of the gutter, so they make one column.
            .frame(width: gutter * 0.6)
            .frame(width: gutter, alignment: .leading)
            .alignmentGuide(.firstTextBaseline) { [lift] d in d[VerticalAlignment.center] + lift }
            content
        }
    }
}

/// A key at Booth size: its code in its key colour, semibold with monospaced digits, and nothing round it. With
/// `played`, the tuning fork says the song is played in this key for the hop (`⑂ 2B`). No key is empty
/// (never a "?"; docs/design/usability-1.md, 2), with a small spinner while `songID` waits to be analysed.
struct BoothKeyCode: View {
    let key: MusicalKey?
    let size: CGFloat
    var played = false
    var songID: String?

    var body: some View {
        HStack(spacing: size * 0.2) {
            if played {
                Image(systemName: "tuningfork")
                    .font(.booth(size * 0.75, weight: .semibold))
                    .accessibilityHidden(true)
            }
            if let key {
                // KeyBadge's face, SF Pro with monospaced digits: SF Mono's slashed zero and seriffed 1 made
                // 10, 11 and 12 read as another face beside 2B and the BPMs (group B's gate, 2026-11-29).
                Text(verbatim: KeyName.code(key))
                    .font(.booth(size, weight: .semibold).monospacedDigit())
                    // "8A, A minor", as every other key says it, not the bare code.
                    .accessibilityLabel(Text(verbatim: KeyName.accessibilityLabel(key)))
            } else if let songID {
                KeyFindingSpinner(songID: songID, diameter: size * 0.8)
            }
        }
        .foregroundStyle(key.map { KeyPalette.color($0, scheme: .dark) } ?? Color.boothInk2)
        .fixedSize()
    }
}

/// A BPM at Booth size: monospaced digits in `boothInk2`.
struct BoothBPM: View {
    let bpm: Double?
    let size: CGFloat

    var body: some View {
        if let bpm {
            Text(verbatim: BPMText.whole(bpm))
                .font(.booth(size))
                .monospacedDigit()
                .foregroundStyle(Color.boothInk2)
                .fixedSize()
        }
    }
}

/// Words set as a Text sets them, a space apart on a shared baseline and broken onto the next line between
/// words, never inside one; each subview is a word (or, last, a word with what goes after it, which then never
/// goes onto a line by itself). Lines sit a line's height apart. Up Next's "Echo Out, 8 bars" and its rating star.
struct BoothWordFlow: Layout {
    /// A space's width in the words' font.
    let space: CGFloat

    /// A space's width in Booth's type at `fontSize`.
    static func space(fontSize: CGFloat) -> CGFloat {
        let font = StarMapFont.systemFont(ofSize: fontSize, weight: .regular)
        return NSAttributedString(string: " ", attributes: [.font: font]).size().width
    }

    private struct Line {
        var items: [Int] = []
        var width: CGFloat = 0
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
    }

    private func lines(_ width: CGFloat?, _ subviews: Subviews) -> ([Line], [CGSize]) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        var lines: [Line] = []
        var line = Line()
        for (i, view) in subviews.enumerated() {
            let size = sizes[i]
            let x = line.items.isEmpty ? 0 : line.width + space
            if let width, !line.items.isEmpty, x + size.width > width {
                lines.append(line)
                line = Line()
            }
            line.width = (line.items.isEmpty ? 0 : line.width + space) + size.width
            line.items.append(i)
            let baseline = view.dimensions(in: .unspecified)[VerticalAlignment.firstTextBaseline]
            line.ascent = max(line.ascent, baseline)
            line.descent = max(line.descent, size.height - baseline)
        }
        if !line.items.isEmpty { lines.append(line) }
        return (lines, sizes)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (lines, _) = lines(proposal.width, subviews)
        return CGSize(
            width: lines.map(\.width).max() ?? 0,
            height: lines.reduce(0) { $0 + $1.ascent + $1.descent }
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (lines, sizes) = lines(bounds.width, subviews)
        var y = bounds.minY
        for line in lines {
            var x = bounds.minX
            for i in line.items {
                let baseline = subviews[i].dimensions(in: .unspecified)[VerticalAlignment.firstTextBaseline]
                subviews[i].place(
                    at: CGPoint(x: x, y: y + line.ascent - baseline), anchor: .topLeading, proposal: ProposedViewSize(sizes[i])
                )
                x += sizes[i].width + space
            }
            y += line.ascent + line.descent
        }
    }
}

/// The rating star on the capitals of Booth's line (docs/design/rating-mark.md).
struct BoothRatingMark: View {
    let rating: Int
    let width: CGFloat
    let lineSize: CGFloat

    var body: some View {
        if rating > 0 {
            // The same cap-height alignment as the gutter star.
            let lift = lineSize * 0.35
            RatingStarMark(rating, width: width)
                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + lift }
        }
    }
}

extension BoothPrediction.BandColor {
    var color: Color {
        switch self {
        case .good: .bandGood
        case .trick: .bandTrick
        case .hard: .bandHard
        }
    }
}

/// Words and times for Booth.
enum BoothText {
    /// A time to speak: "3 minutes 12 seconds".
    static func spokenTime(_ seconds: Double) -> String {
        // Clamped as CueTime.format is: Int(_:) traps on infinity or a huge cue from a hand-edited backup
        // (docs/research/2026-11-28-app-bughunt.md, finding 2).
        guard seconds.isFinite else { return "" }
        let whole = Int(min(max(0, seconds), CueTime.maxSeconds).rounded())
        return Duration.seconds(whole).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide))
    }

    /// How long the night has run: "2h 10m".
    static func nightLength(_ seconds: TimeInterval) -> String {
        Duration.seconds(Int(seconds)).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
    }

    /// The clock in the strip: "11:42 PM" in the user's own format.
    static func clock(_ date: Date) -> String {
        #if DEBUG
        // `-StarhopBoothClock "11:41 PM"`: a fixed time, for the store screenshots (the real clock says noon).
        if let fixed = DebugFlags.string("StarhopBoothClock") { return fixed }
        #endif
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// A title that ends in a parenthetical, split before it: "I Follow Rivers (The Magician Remix)" is "I
    /// Follow Rivers" and "(The Magician Remix)". Nil with no closing parenthetical, nothing before it, or
    /// parentheses that don't pair up inside it.
    static func parentheticalSplit(_ title: String) -> (head: String, parenthetical: String)? {
        let whole = title.trimmingCharacters(in: .whitespaces)
        guard whole.hasSuffix(")"), let open = whole.range(of: " (", options: .backwards) else { return nil }
        let head = whole[..<open.lowerBound].trimmingCharacters(in: .whitespaces)
        let parenthetical = String(whole[whole.index(after: open.lowerBound)...])
        let opens = parenthetical.filter { $0 == "(" }.count
        let closes = parenthetical.filter { $0 == ")" }.count
        guard !head.isEmpty, parenthetical.count > 2, opens == closes else { return nil }
        return (head, parenthetical)
    }

    /// Facts said as a list, "Echo out, 8 bars": commas, never a chain joined by " · " (art-bar.md, 13).
    static func list(_ words: [String]) -> String {
        words.formatted(.list(type: .and, width: .narrow))
    }

    /// Now, read as one element: "Now playing, brand new chanel$ by Slayyyter, 2B, F sharp major, 126 BPM", and the
    /// position.
    @MainActor
    static func spokenNow(_ song: Song, playedKey: MusicalKey?, position: String?) -> String {
        var parts = [String(localized: .boothSpokenNow(song.display.title, song.display.artists))]
        if let playedKey {
            parts.append(String(localized: .mapSpokenPlayedIn(KeyName.accessibilityLabel(playedKey))))
        } else {
            parts.append(KeyName.accessibilityLabel(song.effectiveKey))
        }
        if let bpm = song.effectiveBPM { parts.append(BPMText.accessibilityLabel(bpm)) }
        if let position { parts.append(position) }
        return parts.joined(separator: ", ")
    }
}
