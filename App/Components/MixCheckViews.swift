import Foundation
import StarhopCore
import SwiftUI

/// The mix check in words (docs/spec/mix-check.md): the band ("Should work", "Needs a trick: key shift") and
/// one plain line of reasons ("126 to 128 BPM (+1.6%), 8A to 9A, energy up one"). Suggestions are hints,
/// never verdicts, so they stay small and quiet: the band's word in its colour, then the reason in `ink2`,
/// with no capsule (docs/design/rows.md, 3), and the words always carry the meaning (art-bar rule 10).
enum MixCheckText {
    /// The band alone, "Should work", "Needs a trick", "Worth a try", "Hard": the word that leads a band
    /// line, whose reason then names the trick. Nil for proven and unknown pairs.
    static func bandWord(_ result: MixCheckResult) -> LocalizedStringResource? {
        switch result.band {
        case .shouldWork: .mixcheckBandShouldWork
        case .needsTrick: .mixcheckBandNeedsTrick
        case .worthATry: .mixcheckBandWorthATry
        case .hard: .mixcheckBandHard
        case .unlikely: .mixcheckBandUnlikely
        case .proven, .unknown: nil
        }
    }

    /// What follows the band's word and its colon, as Booth's line has it: for Needs a trick the trick leads
    /// ("ride the pitch, 126 to 133 BPM (+5.5%), …"; a key shift's clause already leads the line), then the
    /// reasons, starting in lower case.
    static func reason(_ result: MixCheckResult, from: Song, to: Song) -> String {
        reasonClauses(result, from: from, to: to).all.joined(separator: ", ")
    }

    /// `reason`'s clauses: the trick first for Needs a trick, then the line's (the pair card sets as many as fit).
    static func reasonClauses(_ result: MixCheckResult, from: Song, to: Song) -> Clauses {
        var clauses = Self.clauses(result, from: from, to: to)
        guard result.band == .needsTrick else { return clauses }
        let trick: LocalizedStringResource? = switch result.trick {
        case .pitch?: .boothMixTrickPitch
        case .cut?: .boothMixTrickCut
        case .keyShift?, nil: nil
        }
        guard let trick else { return clauses }
        clauses.reasons.insert(String(localized: trick), at: 0)
        return clauses
    }

    /// A line's clauses, in lower case: the reasons, then what they were based on.
    struct Clauses: Hashable {
        /// "126 to 128 BPM (+1.6%)", "8A to 9A", "energy up one": what set the band first, then the rest.
        var reasons: [String]
        /// "based on tempo and key only" when something's missing, "keys estimated" for an estimate: always last.
        var basis: [String]

        var all: [String] { reasons + basis }
    }

    /// The band's words, with the trick for "Needs a trick" (which always has one). Nil for proven and
    /// unknown pairs, which say nothing here.
    static func band(_ result: MixCheckResult) -> LocalizedStringResource? {
        switch result.band {
        case .shouldWork: .mixcheckBandShouldWork
        case .needsTrick:
            switch result.trick {
            case .pitch?: .mixcheckTrickPitch
            case .keyShift?: .mixcheckTrickKeyShift
            case .cut?: .mixcheckTrickCut
            case nil: .mixcheckBandNeedsTrick
            }
        case .worthATry: .mixcheckBandWorthATry
        case .hard: .mixcheckBandHard
        case .unlikely: .mixcheckBandUnlikely
        case .proven, .unknown: nil
        }
    }

    /// The band's colour: green, amber (Needs a trick and Worth a try), rose; Unlikely is never suggested,
    /// so it has none.
    static func color(_ band: MixBand) -> Color {
        switch band {
        case .shouldWork: .bandGood
        case .needsTrick, .worthATry: .bandTrick
        case .hard: .bandHard
        case .proven: .goldText
        case .unlikely, .unknown: .ink2
        }
    }

    /// "126 to 128 BPM (+1.6%), 8A to 9A, energy up one", with "works if you pitch Ritual down a semitone"
    /// when a shift wins, "another genre, 10 years apart" when genre and era hold a pair back, and "based on
    /// tempo and key only" when something's missing.
    ///
    /// The spec's order (tempo, key, energy, then the shift and genre), except that for Needs a trick and
    /// Worth a try the clause that set the band comes first (`MixCheckResult.lead`): the tempo for pitch, the
    /// shift for a key shift, the clash or the leap for a cut, genre and era for Worth a try. When the line
    /// is cut off, the part still showing explains the band (desk 2026-11-18-mixcheck). Its first letter is a
    /// capital unless `capitalized` is false (after a band's colon).
    static func line(_ result: MixCheckResult, from: Song, to: Song, capitalized: Bool = true) -> String {
        let line = clauses(result, from: from, to: to).all.joined(separator: ", ")
        return capitalized ? line.prefix(1).uppercased() + line.dropFirst() : line
    }

    /// `line`'s clauses, before they're joined.
    static func clauses(_ result: MixCheckResult, from: Song, to: Song) -> Clauses {
        let reasons = result.reasons
        var clauses: [(lead: MixCheckResult.Lead, text: String)] = []
        if let tempo = reasons.tempo {
            // Whole, as the rows beside them show (art director, 2026-11-18); the percent keeps its decimal.
            let a = BPMText.whole(tempo.fromBPM)
            let b = BPMText.whole(tempo.toBPM)
            let change = percent(tempo)
            let text = switch tempo.multiplier {
            case .single: String(localized: .mixcheckReasonTempo(a, b, change))
            case .double: String(localized: .mixcheckReasonTempoDouble(a, b, change))
            case .half: String(localized: .mixcheckReasonTempoHalf(a, b, change))
            }
            clauses.append((.tempo, text))
        }
        if let key = reasons.key {
            let a = KeyName.code(key.from)
            let text = if key.isPlayedKey, let own = to.effectiveKey, own != key.to {
                String(localized: .mixcheckReasonKeysPlayed(a, KeyName.code(own), KeyName.code(key.to)))
            } else if key.from == key.to {
                String(localized: .mixcheckReasonSameKey(a))
            } else {
                String(localized: .mixcheckReasonKeys(a, KeyName.code(key.to)))
            }
            clauses.append((.key, text))
        }
        if let energy = reasons.energy {
            let step = energy.step
            let text = step == 0
                ? String(localized: .mixcheckReasonEnergySame)
                : String(localized: step > 0 ? .mixcheckReasonEnergyUp(spelled(step)) : .mixcheckReasonEnergyDown(spelled(-step)))
            clauses.append((.energy, text))
        }
        if let shift = reasons.key?.shift, shift != 0 {
            let title = to.display.title
            let text = switch shift {
            case -1: String(localized: .mixcheckShiftDownOne(title))
            case 1: String(localized: .mixcheckShiftUpOne(title))
            case ..<0: String(localized: .mixcheckShiftDownTwo(title))
            default: String(localized: .mixcheckShiftUpTwo(title))
            }
            clauses.append((.keyShift, text))
        }
        if let style = style(result) {
            clauses.append((.genre, style))
        }
        // What set the band goes first; the rest keep their order.
        if let lead = result.lead, let index = clauses.firstIndex(where: { $0.lead == lead }) {
            clauses.insert(clauses.remove(at: index), at: 0)
        }
        var based: [String] = []
        if reasons.isPartial, let basis = basis(reasons) {
            based.append(String(localized: basis))
        }
        // An estimate counts in full for the band from 0.5 up, so the line says so instead.
        if reasons.key?.isEstimated == true {
            based.append(String(localized: .mixcheckReasonKeysEstimated))
        }
        return Clauses(reasons: clauses.map(\.text), basis: based)
    }

    /// "another genre, 10 years apart", for a pair in Needs a trick, Worth a try or Hard whose genre and era
    /// score under 0.5; a gap under five years isn't worth a word.
    private static func style(_ result: MixCheckResult) -> String? {
        guard [.needsTrick, .worthATry, .hard].contains(result.band), let genre = result.reasons.genre, genre.score < 0.5 else {
            return nil
        }
        let gap = genre.yearGap.flatMap { $0 >= 5 ? $0 : nil }
        switch (genre.overlap == 0, gap) {
        case let (true, years?): return String(localized: .mixcheckReasonOtherGenreYearsApart(years))
        case (true, nil): return String(localized: .mixcheckReasonOtherGenre)
        case let (false, years?): return String(localized: .mixcheckReasonYearsApart(years))
        case (false, nil): return nil
        }
    }

    /// The band and the line, for VoiceOver: "Should work. 126 to 128 BPM (+1.6%), 8A to 9A, energy up one."
    static func spoken(_ result: MixCheckResult, from: Song, to: Song) -> String {
        var parts: [String] = []
        if let band = band(result) { parts.append(String(localized: band)) }
        let line = line(result, from: from, to: to)
        if !line.isEmpty { parts.append(line) }
        return parts.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }

    /// "+1.6%", "−12%", "±0.0%": the chips' sign and decimals.
    private static func percent(_ tempo: MixReasons.Tempo) -> String {
        let sign = tempo.percent > 0.05 ? "+" : tempo.percent < -0.05 ? RelationWords.minus : "±"
        let digits = tempo.pitch < 10 ? 1 : 0
        return sign + tempo.pitch.formatted(.number.precision(.fractionLength(digits)).grouping(.never)) + "%"
    }

    /// "one", "two": the energy step in words, as the spec's line says it.
    private static func spelled(_ n: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .spellOut
        return formatter.string(from: NSNumber(value: n)) ?? String(n)
    }

    /// What the line was based on, when the tempo, the key or the energy is missing.
    private static func basis(_ reasons: MixReasons) -> LocalizedStringResource? {
        switch (reasons.tempo != nil, reasons.key != nil, reasons.energy != nil) {
        case (true, true, false): .mixcheckBasisTempoKey
        case (true, false, true): .mixcheckBasisTempoEnergy
        case (false, true, true): .mixcheckBasisKeyEnergy
        case (true, false, false): .mixcheckBasisTempo
        case (false, true, false): .mixcheckBasisKey
        default: nil
        }
    }
}

extension LibraryModel {
    /// The mix check's context for this library: Nick's transitions, the default settings, a pair on its own.
    var mixContext: MixCheck.Context {
        MixCheck.Context(graph: graph)
    }
}

/// The band as a word (docs/design/rows.md, 3): "Should work" semibold in the band's colour, with no capsule
/// or tint at any size. At accessibility sizes it wraps rather than run past the row's edge (audit
/// 2026-11-18 night: one line of "Needs a trick: key shift" at AX5 pushed the Song page past the screen).
struct MixBandWord: View {
    let result: MixCheckResult
    var font: Font = .caption

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if let title = MixCheckText.band(result) {
            let wraps = dynamicTypeSize.isAccessibilitySize
            Text(title)
                .font(font.weight(.semibold))
                .lineLimit(nil)
                .fixedSize(horizontal: !wraps, vertical: true)
                .foregroundStyle(MixCheckText.color(result.band))
        }
    }
}

/// The band line, as Booth draws it (docs/design/booth.md; rows.md, 2 and 3): the band's word semibold in its
/// colour, ": ", then the reason in `ink2`, "Should work: 125 to 126 BPM (+0.8%), 10A to 10A".
/// The visible reason keeps whole clauses. VoiceOver reads the full summary.
struct MixCheckSummary: View {
    let result: MixCheckResult
    let from: Song
    let to: Song
    var lines = 2
    var font: Font = .footnote

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.self) private var environment

    var body: some View {
        MixCheckReason(
            clauses: MixCheckText.reasonClauses(result, from: from, to: to),
            lines: dynamicTypeSize.isAccessibilitySize ? max(3, lines) : lines,
            font: font, band: band, reasonColor: Color(Color.ink2.resolve(in: environment))
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: MixCheckText.spoken(result, from: from, to: to)))
    }

    /// Resolve the run colour here so it follows this row's appearance.
    private var band: AttributedString? {
        guard let word = MixCheckText.bandWord(result) else { return nil }
        var band = AttributedString(String(localized: word))
        band.font = font.weight(.semibold)
        band.foregroundColor = Color(MixCheckText.color(result.band).resolve(in: environment))
        return band
    }
}

/// Lays out complete candidates at the offered width: the first, in `ReasonClauseSelection`'s order, that fits in
/// `lines` lines, else the last. A reason beside a band includes the band in its budget.
///
/// No `ForEach`: SwiftUI's async renderer resolves a `ViewThatFits`'s children during layout, off the main thread, and
/// a `ForEach` there runs its main-actor content closure from that thread, which stopped the app (Jot's Into list,
/// 2026-12-02; WholeCredit has the story). Every candidate's text is made here in `body`, on the main actor, and
/// chained into nested two-child `ViewThatFits` (`firstThatFits`), so the renderer only ever meets `Text`, `AnyView`
/// and `ViewThatFits`, with no closure of ours left to call.
struct MixCheckReason: View {
    let clauses: MixCheckText.Clauses
    let lines: Int
    var font: Font = .footnote
    var band: AttributedString? = nil
    var reasonColor: Color? = nil

    var body: some View {
        let texts = ReasonClauseSelection.candidates(reasons: clauses.reasons, basis: clauses.basis).map(text)
        MixCheckReasonHeight {
            Self.firstThatFits(texts[...])
            Text(verbatim: Array(repeating: "M", count: max(1, lines)).joined(separator: "\n"))
                .fixedSize()
                .hidden()
                .accessibilityHidden(true)
        }
        .font(font)
        .lineLimit(nil)
    }

    /// The first text, with the rest behind it: a `ViewThatFits` of two takes the first where it fits in the height
    /// it's offered and otherwise the second, so nested they take the first that fits and the last when none does,
    /// as one `ViewThatFits` over them all would.
    private static func firstThatFits(_ texts: ArraySlice<AttributedString>) -> AnyView {
        guard let first = texts.first else { return AnyView(EmptyView()) }
        let candidate = Text(first)
            .fixedSize(horizontal: false, vertical: true)
        guard texts.count > 1 else { return AnyView(candidate) }
        let rest = firstThatFits(texts.dropFirst())
        return AnyView(ViewThatFits(in: .vertical) {
            candidate
            rest
        })
    }

    private func text(_ clauses: [String]) -> AttributedString {
        let reason = clauses.joined(separator: ", ")
        let words = if band == nil {
            reason.prefix(1).uppercased() + reason.dropFirst()
        } else {
            reason.isEmpty ? "" : ": " + reason
        }
        var rest = AttributedString(words)
        rest.font = font
        rest.foregroundColor = reasonColor
        return (band ?? AttributedString()) + rest
    }
}

/// Offers the candidates the height of the hidden line sample, and reports the chosen candidate's height. A set's saved
/// line gives its technique and note two lines with it at accessibility sizes (`SavedLineEnd`).
struct MixCheckReasonHeight: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(offer(width: proposal.width, subviews: subviews))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, anchor: .topLeading, proposal: offer(width: proposal.width, subviews: subviews))
    }

    private func offer(width: CGFloat?, subviews: Subviews) -> ProposedViewSize {
        let height = subviews[1].sizeThatFits(.unspecified).height
        return ProposedViewSize(width: width, height: height + 1)
    }
}

/// A row's mark in the Library's Fits filter, after the artist: the band as a word, or for a proven link its
/// rating (its status, "Idea", while it has none).
struct LibraryFitMark: View {
    let result: MixCheckResult

    var body: some View {
        if result.band == .proven, let transition = result.transition {
            if transition.rating.value > 0 {
                RatingStarMark(transition.rating.value)
            } else {
                Text(verbatim: MapText.status(transition))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.ink2)
                    .fixedSize()
            }
        } else {
            MixBandWord(result: result)
        }
    }
}
