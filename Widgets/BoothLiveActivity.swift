#if os(iOS)
import ActivityKit
import SwiftUI
import UIKit
import WidgetKit

/// Booth's Live Activity (docs/design/booth-live-activity.md): the night's Now and Up Next on the Lock
/// Screen, in StandBy and in the Dynamic Island, in Booth's language ("Booth's language, 2026-11-29";
/// art-bar.md rule 16). Each song is its star in a 20pt gutter, Now's ringed and Up Next's plain, with the
/// hop line between them on the Lock Screen; codes are bare in their key colours; type is SF Pro with
/// monospaced digits; black, white ink, key colour the only colour (band colours only in an untried how
/// line). The one gold is Mixed In, the hop's arc over its word in the expanded island, with Back beside it
/// (the afternoon ruling): a long press opens the island, so a tap there is deliberate; the Lock Screen
/// stays a glance. No rail, no chip, no fill. The app starts, updates and ends it
/// (App/Features/Booth/BoothLiveActivity.swift); a tap anywhere else opens Booth on the night.
struct BoothLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BoothActivityAttributes.self) { context in
            BoothActivityLockScreen(state: context.state)
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(Color.boothInk)
                .widgetURL(BoothActivityStyle.link)
        } dynamicIsland: { context in
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    BoothActivityIslandLeading(state: state)
                        .booth()
                }
                DynamicIslandExpandedRegion(.center) {
                    BoothActivityIslandNow(state: state)
                        .booth()
                }
                DynamicIslandExpandedRegion(.trailing) {
                    BoothActivityPosition(now: state.now, showsLength: false)
                        .padding(.trailing, 6)
                        .booth()
                }
                DynamicIslandExpandedRegion(.bottom) {
                    BoothActivityIslandBottom(state: state, nightID: context.attributes.nightID)
                        .padding(.horizontal, 6)
                        .booth()
                }
            } compactLeading: {
                BoothActivityIslandKey(code: state.now.key, spoken: .now)
                    .booth()
            } compactTrailing: {
                BoothActivityIslandNext(next: state.next)
                    .booth()
            } minimal: {
                BoothActivityIslandKey(code: state.now.key, spoken: .now)
                    .booth()
            }
            .keylineTint(BoothActivityStyle.keyColor(state.now.key) ?? Color.ink3)
            .widgetURL(BoothActivityStyle.link)
        }
    }
}

// MARK: - Lock Screen and StandBy

/// "Now" with the position estimate top right; Now's star, ringed, beside its title, code and BPM; the hop
/// line down to Up Next's star, beside "Up Next" and its title, code and BPM; then one line of how. With no
/// Up Next, "Up Next" and "Pick what's next" under it, and no second star and no line.
struct BoothActivityLockScreen: View {
    let state: BoothActivityState

    var body: some View {
        // The how line is the first thing to go when the text is large (the system caps the frame).
        ViewThatFits(in: .vertical) {
            content(showsHow: true)
            content(showsHow: false)
        }
        .padding(16)
        .booth()
    }

    private func content(showsHow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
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

/// Now's row and Up Next's, each led by its star in the gutter, with the hop line from star to star; then
/// the how line under them: the Lock Screen's body.
private struct BoothActivityPair: View {
    let state: BoothActivityState
    let showsHow: Bool

    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 17

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 0) {
                BoothActivityGutter(now: state.now.key, next: state.next, rowHeight: BoothActivityStyle.lineHeight(titleSize, .semibold))
                VStack(alignment: .leading, spacing: 0) {
                    BoothActivitySongRow(title: state.now.title, key: state.now.key, shifted: state.now.isKeyShifted, bpm: state.now.bpm)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: state.now.spoken))
                    Group {
                        if let next = state.next {
                            VStack(alignment: .leading, spacing: 2) {
                                BoothActivityLabel(.upNext)
                                BoothActivitySongRow(title: next.title, key: next.key, shifted: next.isKeyShifted, bpm: next.bpm)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(Text(verbatim: next.spoken))
                        } else {
                            VStack(alignment: .leading, spacing: 2) {
                                BoothActivityLabel(.upNext)
                                BoothActivityPickNext()
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.top, 12)
                }
            }
            // The stack is as tall as the rows, and the gutter's line fills it from star to star.
            .fixedSize(horizontal: false, vertical: true)
            if showsHow, let how = state.next?.how {
                BoothActivityHow(how: how)
                    .padding(.leading, BoothActivityStyle.gutter)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The Lock Screen's gutter: Now's ringed star on the middle of its title's capitals, Up Next's plain star on
/// its title's, and the hop line between them, from the ring's edge to Up Next's dot's. With no Up Next, Now's
/// star alone. As tall as the rows beside it; `rowHeight` is a title row's, the first and last row here.
private struct BoothActivityGutter: View {
    let now: String?
    let next: BoothActivityState.Next?
    let rowHeight: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let next {
                BoothActivityHopLine(from: now, to: next.key, untried: next.isUntried)
                    .padding(.top, rowHeight / 2 + BoothActivityStar.ringDiameter / 2)
                    .padding(.bottom, rowHeight / 2 + BoothActivityStar.nextDiameter / 2)
            }
            VStack(alignment: .leading, spacing: 0) {
                BoothActivityStar(key: now, isNow: true)
                    .frame(height: rowHeight)
                Spacer(minLength: 0)
                if let next {
                    BoothActivityStar(key: next.key, isNow: false, hollow: next.isUntried)
                        .frame(height: rowHeight)
                }
            }
        }
        .frame(width: BoothActivityStyle.gutter, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .accessibilityHidden(true)
    }
}

// MARK: - Dynamic Island

/// Expanded, leading: Now's ringed star and its code. No hop line in the island: the system leaves about 8pt
/// between the leading region and the bottom one (starhop-phone, 2026-11-29), so a line drawn by each region
/// broke into two, one of them a stub with no star at its foot. The two stars, one over the other in the same
/// column, carry the hop alone, as the spec rules when the regions break it: never a line without a star at
/// each end. Mixed In's arc, dotted in both key colours, is the island's hop.
private struct BoothActivityIslandLeading: View {
    let state: BoothActivityState

    @ScaledMetric(relativeTo: .subheadline) private var codeSize: CGFloat = 15

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            BoothActivityStar(key: state.now.key, isNow: true)
                .frame(width: BoothActivityStyle.gutter, alignment: .leading)
            BoothActivityCode(code: state.now.key, shifted: state.now.isKeyShifted, size: codeSize)
        }
        .padding(.leading, 6)
        .accessibilityHidden(true)
    }
}

/// Expanded, centre: Now's title and BPM.
private struct BoothActivityIslandNow: View {
    let state: BoothActivityState

    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 17
    @ScaledMetric(relativeTo: .subheadline) private var digitSize: CGFloat = 15

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: state.now.title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(Color.boothInk)
                .lineLimit(1)
                .truncationMode(.tail)
            if let bpm = state.now.bpm {
                Text(verbatim: bpm)
                    .font(.system(size: digitSize).monospacedDigit())
                    .foregroundStyle(Color.boothInk2)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: state.now.spoken))
    }
}

/// Expanded, bottom: Up Next's star under Now's, "Up Next", its title, code and BPM; then Back and Mixed In.
/// The how line stays out of the island for good (ruling c): the Lock Screen is the glance, the island the
/// hand.
private struct BoothActivityIslandBottom: View {
    let state: BoothActivityState
    let nightID: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            BoothActivityIslandUpNext(state: state)
            BoothActivityButtons(state: state, nightID: nightID)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Up Next's row in the island: its star in the gutter, under Now's, then "Up Next", the title, and the code
/// and BPM trailing. With no Up Next, "Up Next" and "Pick what's next", lead-aligned where the title would
/// start, and no star.
private struct BoothActivityIslandUpNext: View {
    let state: BoothActivityState

    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 17

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            ZStack {
                if let next = state.next {
                    BoothActivityStar(key: next.key, isNow: false, hollow: next.isUntried)
                }
            }
            .frame(width: BoothActivityStyle.gutter, alignment: .leading)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                BoothActivityLabel(.upNext)
                    .fixedSize()
                if let next = state.next {
                    BoothActivitySongRow(title: next.title, key: next.key, shifted: next.isKeyShifted, bpm: next.bpm)
                } else {
                    BoothActivityPickNext()
                    Spacer(minLength: 0)
                }
            }
        }
        .frame(minHeight: BoothActivityStyle.lineHeight(titleSize, .semibold))
        .modifier(BoothActivitySpoken(spoken: state.next?.spoken))
    }
}

/// Up Next read as one element: its own words, or with nothing picked "Up Next, Pick what's next" as the two
/// labels say it.
private struct BoothActivitySpoken: ViewModifier {
    let spoken: String?

    func body(content: Content) -> some View {
        if let spoken {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: spoken))
        } else {
            content
                .accessibilityElement(children: .combine)
        }
    }
}

/// Back, its glyph and word in `boothInk2`, leading; Mixed In, the hop's arc over the word in `goldText`,
/// with no fill, trailing. Each is half the row and at least 44pt tall, the whole half its target, and the
/// two words sit on one baseline. Mixed In is gone with no Up Next, and Back on the night's first song: each
/// would do nothing. Each runs its intent in the app on this night.
private struct BoothActivityButtons: View {
    let state: BoothActivityState
    let nightID: String

    @ScaledMetric(relativeTo: .headline) private var size: CGFloat = 17

    var body: some View {
        if state.backTo != nil || state.next != nil {
            // Each half keeps its place when the other's gone: Mixed In stays half the width and trailing on
            // the night's first song.
            HStack(spacing: 12) {
                ZStack(alignment: .bottomLeading) {
                    Color.clear.frame(height: 0)
                    if let backTo = state.backTo {
                        Button(intent: BoothBackIntent(nightID: nightID)) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Image(systemName: "arrow.uturn.backward")
                                Text(LocalizedStringResource("booth.back"))
                            }
                            .font(.system(size: size))
                            .foregroundStyle(Color.boothInk2)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .bottomLeading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(backTo.isEmpty
                            ? Text(LocalizedStringResource("booth.back"))
                            : Text(LocalizedStringResource("booth.backTo", defaultValue: "Back to \(backTo)")))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ZStack(alignment: .bottom) {
                    Color.clear.frame(height: 0)
                    if let next = state.next {
                        Button(intent: BoothMixInIntent(nightID: nightID)) {
                            VStack(spacing: 1) {
                                BoothActivityHop(from: state.now.key, to: next.key, untried: next.isUntried)
                                Text(LocalizedStringResource("booth.mixedIn"))
                                    .font(.system(size: size, weight: .semibold))
                                    .foregroundStyle(Color.goldText)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .bottom)
                            .contentShape(Rectangle())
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

/// Mixed In's hop, as Booth draws it at the activity's size: a 68pt arc in a 2pt `starGold` stroke (3 with
/// Increase Contrast), its ends dotted in Now's key colour and Up Next's. No fill, no shape behind it.
private struct BoothActivityHop: View {
    let from: String?
    let to: String?
    /// Up Next is a guess: the trailing end is a hollow ring, as Booth draws a guess.
    var untried = false

    @Environment(\.colorSchemeContrast) private var contrast

    private static let span: CGFloat = 68
    private static let rise: CGFloat = 10
    private static let dot: CGFloat = 6

    var body: some View {
        ZStack(alignment: .bottom) {
            BoothActivityArc()
                .stroke(Color.starGold, style: StrokeStyle(lineWidth: contrast == .increased ? 3 : 2, lineCap: .round))
                .frame(width: Self.span, height: Self.rise)
                .padding(.bottom, Self.dot / 2)
            HStack(spacing: 0) {
                Circle()
                    .fill(BoothActivityStyle.keyColor(from) ?? Color.ink3)
                    .frame(width: Self.dot, height: Self.dot)
                Spacer(minLength: 0)
                if untried {
                    Circle()
                        .strokeBorder(BoothActivityStyle.keyColor(to) ?? Color.ink3, lineWidth: contrast == .increased ? 2 : 1.5)
                        .frame(width: Self.dot, height: Self.dot)
                } else {
                    Circle()
                        .fill(BoothActivityStyle.keyColor(to) ?? Color.ink3)
                        .frame(width: Self.dot, height: Self.dot)
                }
            }
            .frame(width: Self.span + Self.dot)
        }
        .padding(.top, 2)
        .accessibilityHidden(true)
    }
}

/// The hop's arc: from the leading bottom corner to the trailing one, rising to the top between them (Booth's
/// `HopArc`).
private struct BoothActivityArc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY),
            control: CGPoint(x: rect.midX, y: rect.minY - rect.height * 0.9)
        )
        return path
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
                    .foregroundStyle(BoothActivityStyle.keyColor(code) ?? Color.boothInk2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                Image(systemName: "music.note")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.boothInk2)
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
                    .foregroundStyle(Color.boothInk2)
                BoothActivityIslandKey(code: next.key, spoken: .upNext)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(BoothActivityStyle.spokenKey(next.key, .upNext))
        } else {
            Image(systemName: "headphones")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.boothInk2)
                .accessibilityLabel(Text(LocalizedStringResource("booth.pickNext")))
        }
    }
}

// MARK: - Parts

/// "Now" and "Up Next": Booth's label style (booth.md), title case as written, 13pt semibold, no tracking,
/// in `ink3` (4.6:1 on black, its one allowed use as text); `boothInk2` with Increase Contrast, as Booth's.
private struct BoothActivityLabel: View {
    enum Which {
        case now
        case upNext
    }

    let which: Which

    init(_ which: Which) {
        self.which = which
    }

    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .footnote) private var size: CGFloat = 13

    var body: some View {
        Text(LocalizedStringResource(which == .now ? "booth.label.now" : "booth.label.upNext"))
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(contrast == .increased ? Color.boothInk2 : Color.ink3)
            .lineLimit(1)
    }
}

/// A song's star, as Booth and the Star Map draw it, at the activity's size, with no disc behind it. Now's is
/// a 6pt dot in its key colour inside a ring stroke in the same colour, unfilled (2pt with Increase Contrast).
/// Up Next's is its 7pt dot alone; an untried pick, a guess, is hollow, a 7pt ring in the key colour (1.5pt
/// stroke, 2pt with Increase Contrast), so a guess never looks like the DJ's own work. No key is `ink3`. It
/// sits centred 7.5pt into the gutter, so the stars and the line between them make one column.
private struct BoothActivityStar: View {
    let key: String?
    let isNow: Bool
    var hollow = false

    @Environment(\.colorSchemeContrast) private var contrast

    static let dotDiameter: CGFloat = 6
    static let ringDiameter: CGFloat = 13
    static let nextDiameter: CGFloat = 7
    /// The star's square, its centre on the gutter's column.
    static let frameSide: CGFloat = 15

    var body: some View {
        let color = BoothActivityStyle.keyColor(key) ?? Color.ink3
        let stroke: CGFloat = contrast == .increased ? 2 : 1.5
        ZStack {
            if isNow {
                Circle()
                    .strokeBorder(color, lineWidth: stroke)
                    .frame(width: Self.ringDiameter, height: Self.ringDiameter)
                Circle()
                    .fill(color)
                    .frame(width: Self.dotDiameter, height: Self.dotDiameter)
            } else if hollow {
                Circle()
                    .strokeBorder(color, lineWidth: stroke)
                    .frame(width: Self.nextDiameter, height: Self.nextDiameter)
            } else {
                Circle()
                    .fill(color)
                    .frame(width: Self.nextDiameter, height: Self.nextDiameter)
            }
        }
        .frame(width: Self.frameSide, height: Self.frameSide)
        .accessibilityHidden(true)
    }
}

/// The hop line: 2pt, on the stars' column, from Now's key colour into Up Next's (the played key if
/// shifted), solid for a saved transition and dashed (5, 4) for an untried one. Always between two stars;
/// as tall as its frame.
private struct BoothActivityHopLine: View {
    let from: String?
    let to: String?
    let untried: Bool

    var body: some View {
        let top = BoothActivityStyle.keyColor(from) ?? Color.ink3
        let bottom = BoothActivityStyle.keyColor(to) ?? Color.ink3
        BoothActivityVerticalLine()
            .stroke(
                LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom),
                style: StrokeStyle(lineWidth: BoothActivityStyle.lineWidth, dash: untried ? [5, 4] : [])
            )
            .frame(width: BoothActivityStyle.lineWidth)
            .padding(.leading, BoothActivityStar.frameSide / 2 - BoothActivityStyle.lineWidth / 2)
            .accessibilityHidden(true)
    }
}

/// A line down the middle of its frame.
private struct BoothActivityVerticalLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return path
    }
}

/// A title (17pt semibold, one line, cut at the tail), then the code and the BPM trailing in fixed columns, so
/// Now's and Up Next's line up.
private struct BoothActivitySongRow: View {
    let title: String
    let key: String?
    let shifted: Bool
    let bpm: String?

    @ScaledMetric(relativeTo: .headline) private var titleSize: CGFloat = 17
    @ScaledMetric(relativeTo: .subheadline) private var digitSize: CGFloat = 15

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: title)
                .font(.system(size: titleSize, weight: .semibold))
                .foregroundStyle(Color.boothInk)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
            BoothActivityCode(code: key, shifted: shifted, size: digitSize)
            // "000" sets the column's width, so a two-digit tempo doesn't move the code.
            ZStack(alignment: .trailing) {
                Text(verbatim: "000").hidden()
                Text(verbatim: bpm ?? "")
            }
            .font(.system(size: digitSize).monospacedDigit())
            .foregroundStyle(Color.boothInk2)
            .fixedSize()
        }
    }
}

/// A key as Booth writes it: the code bare in its key colour, SF Pro semibold with monospaced digits, with no
/// tint, chip or corners; the tuning fork in the same colour when the hop plays it in a shifted key
/// (`⑂ 2B`). No key is nothing (never a "?").
private struct BoothActivityCode: View {
    let code: String?
    let shifted: Bool
    let size: CGFloat

    var body: some View {
        if let code {
            HStack(spacing: size * 0.2) {
                if shifted {
                    Image(systemName: "tuningfork")
                        .font(.system(size: size * 0.75, weight: .semibold))
                }
                Text(verbatim: code)
                    .font(.system(size: size, weight: .semibold).monospacedDigit())
            }
            .foregroundStyle(BoothActivityStyle.keyColor(code) ?? Color.boothInk2)
            .fixedSize()
        }
    }
}

/// "≈ 2:58 / 3:41", running by itself from Mixed In's time minus Now's in cue; "≈ 2:58" without the length
/// (or with `showsLength` off, in the island). SF Pro with monospaced digits in `boothInk2`. Left out for the
/// night's first song, and in Always-On and StandBy at night, where it would sit still and be wrong.
private struct BoothActivityPosition: View {
    let now: BoothActivityState.Now
    let showsLength: Bool

    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @ScaledMetric(relativeTo: .subheadline) private var digitSize: CGFloat = 15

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
            .font(.system(size: digitSize).monospacedDigit())
            .foregroundStyle(Color.boothInk2)
            .lineLimit(1)
            .multilineTextAlignment(.trailing)
            .frame(maxWidth: showsLength ? 140 : 76, alignment: .trailing)
        }
    }
}

/// "Pick what's next" in `boothInk2`, as Booth says it.
private struct BoothActivityPickNext: View {
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 15

    var body: some View {
        Text(LocalizedStringResource("booth.pickNext"))
            .font(.system(size: size))
            .foregroundStyle(Color.boothInk2)
            .lineLimit(1)
    }
}

/// The one line of how, SF Pro throughout. Proven: "Out 3:12 → In 0:32 · Echo Out", 15pt semibold with
/// monospaced digits in `boothInk`, the technique after the dot in the same face. Untried: the band word in
/// its colour, a colon, then Mix check's reason in `boothInk2`.
private struct BoothActivityHow: View {
    let how: BoothActivityState.How

    @Environment(\.self) private var environment
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 15

    var body: some View {
        Group {
            switch how {
            case let .proven(cues, technique):
                Text(verbatim: [cues, technique].compactMap { $0 }.joined(separator: " \u{00B7} "))
                    .font(.system(size: size, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.boothInk)
            case let .cues(line):
                Text(verbatim: line)
                    .font(.system(size: size, weight: .semibold).monospacedDigit())
                    .foregroundStyle(Color.boothInk)
            case let .band(band, word, reason):
                Text(bandLine(band, word: word, reason: reason))
                    .font(.system(size: size))
            }
        }
        .lineLimit(1)
        .truncationMode(.tail)
    }

    /// The colours are resolved in the view's own environment (dark, and Increase Contrast if it's on): an
    /// asset colour inside an attributed string reads as its light variant otherwise.
    private func bandLine(_ band: BoothActivityState.Band, word: String, reason: String) -> AttributedString {
        var head = AttributedString(word)
        head.foregroundColor = Color(BoothActivityStyle.bandColor(band).resolve(in: environment))
        head.font = .system(size: size, weight: .semibold)
        var tail = AttributedString(reason.isEmpty ? "" : ": " + reason)
        tail.foregroundColor = Color(Color.boothInk2.resolve(in: environment))
        return head + tail
    }
}

// MARK: - Style

extension View {
    /// Booth is dark always: the app's tokens (`boothInk`, `boothInk2`, `ink3`, `starGold`, `goldText`, the
    /// bands) read in their dark values, and their dark high-contrast ones with Increase Contrast, whatever
    /// the system's appearance behind the Lock Screen.
    fileprivate func booth() -> some View {
        environment(\.colorScheme, .dark)
    }
}

/// What the activity needs beyond the app's colour tokens, which the extension compiles from the app's asset
/// catalog. Key colours come from `KeyPalette`, which the extension compiles too.
enum BoothActivityStyle {
    /// The hop line's width.
    static let lineWidth: CGFloat = 2
    /// The stars' column on the leading edge: every title starts at its edge.
    static let gutter: CGFloat = 20

    /// Opens Booth on the night (the app answers `starhop://booth`).
    static let link = URL(string: "starhop://booth")!

    static func bandColor(_ band: BoothActivityState.Band) -> Color {
        switch band {
        case .good: .bandGood
        case .trick: .bandTrick
        case .hard: .bandHard
        }
    }

    /// A Camelot code's colour on dark ("2B"), or nil for no key or one that doesn't read.
    static func keyColor(_ code: String?) -> Color? {
        guard let code, let letter = code.last, letter == "A" || letter == "B",
              let number = Int(code.dropLast()), (1...12).contains(number) else { return nil }
        let srgb = KeyPalette.color(camelotNumber: number, b: letter == "B", scheme: .dark)
        return Color(.sRGB, red: srgb.red, green: srgb.green, blue: srgb.blue)
    }

    /// A one-line row's height in SF Pro at `size`: a title row's, which the stars sit in the middle of (the
    /// middle of SF Pro's capitals is within a tenth of a point of the line's).
    static func lineHeight(_ size: CGFloat, _ weight: UIFont.Weight) -> CGFloat {
        UIFont.systemFont(ofSize: size, weight: weight).lineHeight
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
