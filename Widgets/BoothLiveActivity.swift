#if os(iOS)
import ActivityKit
import SwiftUI
import WidgetKit

/// Booth's Live Activity (docs/design/booth-live-activity.md): the night's Now and Up Next on the Lock
/// Screen, in StandBy and in the Dynamic Island, with the hop line between them. Booth's rules in the
/// system's frames: black, white ink, key colour the only colour (band colours only in an untried how
/// line). The one gold is Mixed In, in the expanded island only, with Back beside it (the afternoon
/// ruling): a long press opens the island, so a tap there is deliberate; the Lock Screen stays a glance.
/// The app starts, updates and ends it (App/Features/Booth/BoothLiveActivity.swift); a tap anywhere else
/// opens Booth on the night.
struct BoothLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BoothActivityAttributes.self) { context in
            BoothActivityLockScreen(state: context.state)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(BoothActivityStyle.ink)
                .widgetURL(BoothActivityStyle.link)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    BoothActivityKeyBadge(code: state.now.key, shifted: state.now.isKeyShifted)
                        .padding(.leading, 6)
                        .accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.center) {
                    BoothActivityIslandNow(state: state)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    BoothActivityPosition(now: state.now, showsLength: false)
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    // When the island runs short, the how line goes first, never the buttons. Under the 160pt cap
                    // it does on an iPhone 17 Pro: Up Next, the how line and the 36pt buttons don't all fit, even
                    // with tighter spacing. (A closer bottom margin made the system pick the how line and then cut
                    // Mixed In off, so the margins are the system's.)
                    ViewThatFits(in: .vertical) {
                        BoothActivityIslandBottom(state: state, nightID: context.attributes.nightID, showsHow: true)
                        BoothActivityIslandBottom(state: state, nightID: context.attributes.nightID, showsHow: false)
                    }
                    .padding(.horizontal, 6)
                    .padding(.top, 6)
                }
            } compactLeading: {
                BoothActivityIslandKey(code: state.now.key, spoken: .now)
            } compactTrailing: {
                BoothActivityIslandNext(next: state.next)
            } minimal: {
                BoothActivityIslandKey(code: state.now.key, spoken: .now)
            }
            .keylineTint(BoothActivityStyle.keyColor(state.now.key) ?? BoothActivityStyle.ink3)
            .widgetURL(BoothActivityStyle.link)
        }
    }
}

// MARK: - Lock Screen and StandBy

/// NOW with the position estimate top right, Now's title, key and BPM, the hop line down to UP NEXT and its
/// title, key and BPM, and one line of how. With no Up Next, "UP NEXT  Pick what's next" and no line.
struct BoothActivityLockScreen: View {
    let state: BoothActivityState

    var body: some View {
        // The how line is the first thing to go when the text is large (the system caps the frame).
        ViewThatFits(in: .vertical) {
            content(showsHow: true)
            content(showsHow: false)
        }
        .padding(16)
    }

    private func content(showsHow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                BoothActivityLabel(.now)
                Spacer(minLength: 8)
                BoothActivityPosition(now: state.now, showsLength: true)
            }
            .padding(.leading, BoothActivityStyle.gutter)
            BoothActivityPair(state: state, showsHow: showsHow)
        }
    }
}

/// Now's row, then Up Next's, with the hop line in the gutter between them: the Lock Screen's body.
private struct BoothActivityPair: View {
    let state: BoothActivityState
    let showsHow: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: BoothActivityStyle.gutter - BoothActivityStyle.lineWidth) {
                BoothActivityHopLine(from: state.now.key, next: state.next)
                VStack(alignment: .leading, spacing: 10) {
                    BoothActivitySongRow(title: state.now.title, key: state.now.key, shifted: state.now.isKeyShifted, bpm: state.now.bpm)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: state.now.spoken))
                    if let next = state.next {
                        VStack(alignment: .leading, spacing: 3) {
                            BoothActivityLabel(.upNext)
                            BoothActivitySongRow(title: next.title, key: next.key, shifted: next.isKeyShifted, bpm: next.bpm)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: next.spoken))
                    } else {
                        BoothActivityPickNext()
                    }
                }
            }
            // The stack is as tall as the two rows, and the line fills it.
            .fixedSize(horizontal: false, vertical: true)
            if showsHow, let how = state.next?.how {
                BoothActivityHow(how: how)
                    .padding(.leading, BoothActivityStyle.gutter)
                    .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - Dynamic Island

/// Expanded, centre: Now's title and BPM.
private struct BoothActivityIslandNow: View {
    let state: BoothActivityState

    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 17
    @ScaledMetric(relativeTo: .subheadline) private var monoSize: CGFloat = 15

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: state.now.title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(BoothActivityStyle.ink)
                .lineLimit(1)
                .truncationMode(.tail)
            if let bpm = state.now.bpm {
                // SF Pro with monospaced digits, as Booth's BPMs and key codes (Booth round 3's gate).
                Text(verbatim: bpm)
                    .font(.system(size: monoSize).monospacedDigit())
                    .foregroundStyle(BoothActivityStyle.ink2)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: state.now.spoken))
    }
}

/// Expanded, bottom: Up Next, then Back and Mixed In.
private struct BoothActivityIslandBottom: View {
    let state: BoothActivityState
    let nightID: String
    let showsHow: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            BoothActivityUpNext(state: state, showsHow: showsHow)
            BoothActivityButtons(state: state, nightID: nightID)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The hop line, UP NEXT, Up Next's title, key and BPM, and the how line; or "UP NEXT  Pick what's next",
/// lead-aligned as every other state is.
private struct BoothActivityUpNext: View {
    let state: BoothActivityState
    let showsHow: Bool

    var body: some View {
        if let next = state.next {
            HStack(alignment: .top, spacing: BoothActivityStyle.gutter - BoothActivityStyle.lineWidth) {
                BoothActivityHopLine(from: state.now.key, next: next)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        BoothActivityLabel(.upNext)
                            .fixedSize()
                        BoothActivitySongRow(title: next.title, key: next.key, shifted: next.isKeyShifted, bpm: next.bpm)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: next.spoken))
                    if showsHow, let how = next.how {
                        BoothActivityHow(how: how)
                            .accessibilityHidden(true)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            BoothActivityPickNext()
                .padding(.leading, BoothActivityStyle.gutter)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Back, plain and leading, and Mixed In, a gold capsule half the width, trailing; both 36pt tall. Mixed In
/// is the activity's one gold, with `goldInk` on it. Mixed In is gone with no Up Next, and Back on the
/// night's first song: each would do nothing. Each runs its intent in the app on this night.
private struct BoothActivityButtons: View {
    let state: BoothActivityState
    let nightID: String

    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 15

    var body: some View {
        if state.backTo != nil || state.next != nil {
            // Each half keeps its place when the other's gone: Mixed In stays half the width and trailing on
            // the night's first song.
            HStack(spacing: 12) {
                ZStack(alignment: .leading) {
                    Color.clear.frame(height: 0)
                    if let backTo = state.backTo {
                        Button(intent: BoothBackIntent(nightID: nightID)) {
                            Label {
                                Text(LocalizedStringResource("booth.back"))
                            } icon: {
                                Image(systemName: "arrow.uturn.backward")
                            }
                            .font(.system(size: size))
                            .foregroundStyle(BoothActivityStyle.ink2)
                            .lineLimit(1)
                            .frame(minHeight: 36)
                            .padding(.leading, BoothActivityStyle.gutter)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(backTo.isEmpty
                            ? Text(LocalizedStringResource("booth.back"))
                            : Text(LocalizedStringResource("booth.backTo", defaultValue: "Back to \(backTo)")))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack(alignment: .trailing) {
                    Color.clear.frame(height: 0)
                    if let next = state.next {
                        Button(intent: BoothMixInIntent(nightID: nightID)) {
                            Text(LocalizedStringResource("booth.mixedIn"))
                                .font(.system(size: size, weight: .semibold))
                                .foregroundStyle(BoothActivityStyle.goldInk)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .background(BoothActivityStyle.starGold, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(verbatim: String(localized: LocalizedStringResource("booth.mixedIn")) + ", " + next.title))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

/// Compact leading and minimal: Now's key code in its colour, 13pt semibold with monospaced digits (Booth's
/// face for a code; SF Mono's slashed zero read as another face, Booth round 3's gate), with no tint (the
/// island is already black).
private struct BoothActivityIslandKey: View {
    let code: String?
    let spoken: BoothActivityStyle.KeySpoken

    var body: some View {
        Group {
            if let code {
                Text(verbatim: code)
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(BoothActivityStyle.keyColor(code) ?? BoothActivityStyle.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(BoothActivityStyle.ink2)
            }
        }
        .accessibilityLabel(BoothActivityStyle.spokenKey(code, spoken))
    }
}

/// Compact trailing: → and Up Next's code in its colour (the played key if shifted), or headphones with no
/// Up Next.
private struct BoothActivityIslandNext: View {
    let next: BoothActivityState.Next?

    var body: some View {
        if let next {
            HStack(spacing: 3) {
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(BoothActivityStyle.ink2)
                BoothActivityIslandKey(code: next.key, spoken: .upNext)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(BoothActivityStyle.spokenKey(next.key, .upNext))
        } else {
            Image(systemName: "headphones")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(BoothActivityStyle.ink2)
                .accessibilityLabel(Text(LocalizedStringResource("booth.pickNext")))
        }
    }
}

// MARK: - Parts

/// NOW and UP NEXT: Booth's label style, 11pt semibold capitals with 0.08em tracking in `ink3` (4.6:1 on
/// black, its one allowed use).
private struct BoothActivityLabel: View {
    enum Which {
        case now
        case upNext
    }

    let which: Which

    init(_ which: Which) {
        self.which = which
    }

    @ScaledMetric(relativeTo: .caption2) private var size: CGFloat = 11

    var body: some View {
        Text(LocalizedStringResource(which == .now ? "booth.label.now" : "booth.label.upNext"))
            .textCase(.uppercase)
            .font(.system(size: size, weight: .semibold))
            .tracking(size * 0.08)
            .foregroundStyle(BoothActivityStyle.ink3)
            .lineLimit(1)
    }
}

/// A title (17pt semibold, one line, cut at the tail), then the key badge and the BPM in fixed columns, so
/// Now's and Up Next's line up.
private struct BoothActivitySongRow: View {
    let title: String
    let key: String?
    let shifted: Bool
    let bpm: String?

    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 17
    @ScaledMetric(relativeTo: .subheadline) private var monoSize: CGFloat = 15

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(BoothActivityStyle.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            BoothActivityKeyBadge(code: key, shifted: shifted)
            // "000" sets the column's width, so a two-digit tempo doesn't move the badge.
            ZStack(alignment: .trailing) {
                Text(verbatim: "000").hidden()
                Text(verbatim: bpm ?? "")
            }
            // The badge's face beside it: SF Pro with monospaced digits.
            .font(.system(size: monoSize).monospacedDigit())
            .foregroundStyle(BoothActivityStyle.ink2)
            .fixedSize()
        }
    }
}

/// Booth's key badge at 13pt: the code in its key colour on a 16% tint, semibold with monospaced digits
/// (KeyBadge's face, not SF Mono), 6pt corners, with the tuning fork when the hop shifts it (`⑂ 2B`). No key
/// is the badge's shape in a 1pt `ink3` outline.
private struct BoothActivityKeyBadge: View {
    let code: String?
    let shifted: Bool

    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 13

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 6, style: .continuous) }

    var body: some View {
        let color = BoothActivityStyle.keyColor(code)
        HStack(spacing: size * 0.2) {
            if shifted, code != nil {
                Image(systemName: "tuningfork")
                    .font(.system(size: size * 0.8, weight: .semibold))
            }
            Text(verbatim: code ?? "12B")
                .font(.system(size: size, weight: .semibold).monospacedDigit())
                .opacity(code == nil ? 0 : 1)
        }
        .foregroundStyle(color ?? BoothActivityStyle.ink2)
        .padding(.horizontal, size * 0.4)
        .padding(.vertical, size * 0.15)
        .background(color.map { $0.opacity(0.16) } ?? .clear, in: shape)
        .overlay {
            if code == nil { shape.strokeBorder(BoothActivityStyle.ink3, lineWidth: 1) }
        }
        .fixedSize()
    }
}

/// "≈ 2:58 / 3:41", running by itself from Mixed In's time minus Now's in cue; "≈ 2:58" without the length
/// (or with `showsLength` off, in the island). Left out for the night's first song, and in Always-On and
/// StandBy at night, where it would sit still and be wrong.
private struct BoothActivityPosition: View {
    let now: BoothActivityState.Now
    let showsLength: Bool

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @ScaledMetric(relativeTo: .subheadline) private var monoSize: CGFloat = 15

    var body: some View {
        if let start = now.positionStart, !isLuminanceReduced {
            let length = showsLength ? now.length : nil
            // The timer stops at the song's end; with no length it runs on.
            let end = start.addingTimeInterval(max(1, now.length ?? 99 * 60 + 59))
            let timer = Text(timerInterval: start...end, countsDown: false, showsHours: false)
            Group {
                if let length {
                    BoothActivityStyle.format(
                        String(localized: LocalizedStringResource("booth.activity.position")),
                        timer, Text(verbatim: BoothActivityStyle.time(length))
                    )
                } else {
                    BoothActivityStyle.format(String(localized: LocalizedStringResource("booth.activity.positionShort")), timer)
                }
            }
            .font(.system(size: monoSize, design: .monospaced))
            .monospacedDigit()
            .foregroundStyle(BoothActivityStyle.ink2)
            .lineLimit(1)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: showsLength ? 140 : 76, alignment: .trailing)
        }
    }
}

/// UP NEXT and "Pick what's next" in `boothInk2`, as Booth says it.
private struct BoothActivityPickNext: View {
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 15

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            BoothActivityLabel(.upNext)
            Text(LocalizedStringResource("booth.pickNext"))
                .font(.system(size: size))
                .foregroundStyle(BoothActivityStyle.ink2)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The one line of how. Proven: "Out 3:12 → In 0:32 · Echo out", 15pt mono semibold in `boothInk`.
/// Untried: the band word in its colour, a colon, then Mix check's reason in `boothInk2`.
private struct BoothActivityHow: View {
    let how: BoothActivityState.How

    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 15

    var body: some View {
        Group {
            switch how {
            case let .proven(cues, technique):
                Text(provenLine(cues: cues, technique: technique))
            case let .cues(line):
                Text(verbatim: line)
                    .font(.system(size: size, weight: .semibold, design: .monospaced))
                    .foregroundStyle(BoothActivityStyle.ink)
            case let .band(band, word, reason):
                Text(bandLine(band, word: word, reason: reason))
                    .font(.system(size: size))
            }
        }
        .lineLimit(1)
        .truncationMode(.tail)
    }

    /// The cues mono, as times read; the technique after the dot in the proportional face, since in mono a
    /// word reads as code. The dot and its two spaces are set with the cues: a proportional space after mono
    /// digits is too narrow to read, so "In 0:32·Echo Out" ran together.
    private func provenLine(cues: String?, technique: String?) -> AttributedString {
        let mono = Font.system(size: size, weight: .semibold, design: .monospaced)
        var line = AttributedString()
        if let cues {
            var run = AttributedString(cues + (technique == nil ? "" : " \u{00B7} "))
            run.font = mono
            line += run
        }
        if let technique {
            var run = AttributedString(technique)
            run.font = .system(size: size, weight: .semibold)
            line += run
        }
        line.foregroundColor = BoothActivityStyle.ink
        return line
    }

    private func bandLine(_ band: BoothActivityState.Band, word: String, reason: String) -> AttributedString {
        var head = AttributedString(word)
        head.foregroundColor = BoothActivityStyle.bandColor(band)
        head.font = .system(size: size, weight: .semibold)
        var tail = AttributedString(reason.isEmpty ? "" : ": " + reason)
        tail.foregroundColor = BoothActivityStyle.ink2
        return head + tail
    }
}

/// The hop line: 2pt, in the gutter, from Now's key colour into Up Next's (the played key if shifted),
/// solid for a saved transition and dashed (5, 4) for an untried one. With no Up Next there's no line, and
/// the gutter stays, so nothing moves.
private struct BoothActivityHopLine: View {
    let from: String?
    let next: BoothActivityState.Next?

    var body: some View {
        Canvas { context, size in
            guard let next else { return }
            var path = Path()
            path.move(to: CGPoint(x: size.width / 2, y: 0))
            path.addLine(to: CGPoint(x: size.width / 2, y: size.height))
            let top = BoothActivityStyle.keyColor(from) ?? BoothActivityStyle.ink3
            let bottom = BoothActivityStyle.keyColor(next.key) ?? BoothActivityStyle.ink3
            let shading = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [top, bottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)
            )
            context.stroke(path, with: shading, style: StrokeStyle(lineWidth: BoothActivityStyle.lineWidth, dash: next.isUntried ? [5, 4] : []))
        }
        .frame(width: BoothActivityStyle.lineWidth)
        .frame(maxHeight: .infinity)
        .padding(.vertical, 4)
        .accessibilityHidden(true)
    }
}

// MARK: - Style

/// Booth's colours, spelled out (the extension has no asset catalog): `boothInk`, `boothInk2`, `ink3` and
/// the band colours, their dark values. Key colours come from `KeyPalette`, which the extension compiles.
enum BoothActivityStyle {
    static let ink = Color(.sRGB, red: 1, green: 1, blue: 1)
    static let ink2 = rgb(0xC9CED8)
    static let ink3 = rgb(0x6F7581)
    /// Mixed In's fill and its label: the app's `starGold` and `goldInk`, never white on gold.
    static let starGold = rgb(0xF7B83D)
    static let goldInk = rgb(0x261704)

    /// The hop line's width, and the gutter it sits in before the text.
    static let lineWidth: CGFloat = 2
    static let gutter: CGFloat = 12

    /// Opens Booth on the night (the app answers `starhop://booth`).
    static let link = URL(string: "starhop://booth")!

    static func bandColor(_ band: BoothActivityState.Band) -> Color {
        switch band {
        case .good: rgb(0x61DA92)
        case .trick: rgb(0xFF9044)
        case .hard: rgb(0xD68D98)
        }
    }

    /// A Camelot code's colour on dark ("2B"), or nil for no key or one that doesn't read.
    static func keyColor(_ code: String?) -> Color? {
        guard let code, let letter = code.last, letter == "A" || letter == "B",
              let number = Int(code.dropLast()), (1...12).contains(number) else { return nil }
        let srgb = KeyPalette.color(camelotNumber: number, b: letter == "B", scheme: .dark)
        return Color(.sRGB, red: srgb.red, green: srgb.green, blue: srgb.blue)
    }

    private static func rgb(_ hex: UInt32) -> Color {
        Color(
            .sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// "3:41".
    static func time(_ seconds: Double) -> String {
        Duration.seconds(Int(max(0, seconds).rounded())).formatted(.time(pattern: .minuteSecond))
    }

    enum KeySpoken {
        case now
        case upNext
    }

    /// "Now in 2B", "Up next in 2B".
    static func spokenKey(_ code: String?, _ which: KeySpoken) -> Text {
        guard let code else {
            return Text(LocalizedStringResource(which == .now ? "booth.label.now" : "booth.label.upNext"))
        }
        return switch which {
        case .now: Text(LocalizedStringResource("booth.activity.spokenNowKey", defaultValue: "Now in \(code)"))
        case .upNext: Text(LocalizedStringResource("booth.activity.spokenUpNextKey", defaultValue: "Up next in \(code)"))
        }
    }

    /// A localized format with Text in its one or two `%@`s (`%1$@`, `%2$@`, in that order), so a running
    /// timer can sit inside a catalog string such as "≈ %1$@ / %2$@". The format is already localized, so it
    /// goes to `Text` as a key no table has, which `Text` shows as it is with the arguments in place.
    ///
    /// Written straight through, with no loop: the compiler's string extraction (SWIFT_EMIT_LOC_STRINGS)
    /// never finished on a loop that appended to the interpolation.
    static func format(_ format: String, _ first: Text, _ second: Text? = nil) -> Text {
        let pieces = format.split(separator: #/%(\d+\$)?@/#, omittingEmptySubsequences: false).map(String.init)
        var text = LocalizedStringKey.StringInterpolation(literalCapacity: format.count, interpolationCount: 2)
        text.appendLiteral(pieces.first ?? "")
        text.appendInterpolation(first)
        text.appendLiteral(pieces.count > 1 ? pieces[1] : "")
        if let second, pieces.count > 2 {
            text.appendInterpolation(second)
            text.appendLiteral(pieces[2])
        }
        return Text(LocalizedStringKey(stringInterpolation: text), tableName: "BoothActivityVerbatim")
    }
}
#endif
