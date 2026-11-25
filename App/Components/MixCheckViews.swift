import Foundation
import StarhopCore
import SwiftUI

/// The mix check in words (docs/spec/mix-check.md): the band ("Should work", "Needs a trick: key shift") and
/// one plain line of reasons ("126 to 128 BPM (+1.6%), 8A to 9A, energy up one"). Suggestions are hints,
/// never verdicts, so they stay small and quiet: a caption, a capsule in the band's colour, and the words
/// always carry the meaning (art-bar rule 10).
enum MixCheckText {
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
    /// is cut off, the part still showing explains the band (desk 2026-11-18-mixcheck).
    static func line(_ result: MixCheckResult, from: Song, to: Song) -> String {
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
        var parts = clauses.map(\.text)
        if reasons.isPartial, let basis = basis(reasons) {
            parts.append(String(localized: basis))
        }
        // An estimate counts in full for the band from 0.5 up, so the line says so instead.
        if reasons.key?.isEstimated == true {
            parts.append(String(localized: .mixcheckReasonKeysEstimated))
        }
        let line = parts.joined(separator: ", ")
        return line.prefix(1).uppercased() + line.dropFirst()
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
        let sign = tempo.percent > 0.05 ? "+" : tempo.percent < -0.05 ? RelationChips.minus : "±"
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

/// The band as a capsule, the chips' size and shape: "Should work" in green on a green wash. At accessibility
/// sizes it wraps inside a rounded rectangle instead: one line of "Needs a trick: key shift" at AX5 was wider
/// than the row, and pushed the whole Song page and Find a Path past the screen's edges (audit 2026-11-18
/// night).
struct MixBandBadge: View {
    let result: MixCheckResult

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if let title = MixCheckText.band(result) {
            let color = MixCheckText.color(result.band)
            let wraps = dynamicTypeSize.isAccessibilitySize
            Text(title)
                .font(.caption2.weight(.semibold))
                .lineLimit(wraps ? nil : 1)
                .fixedSize(horizontal: !wraps, vertical: true)
                .padding(.horizontal, wraps ? 8 : 6)
                .padding(.vertical, wraps ? 4 : 2)
                .foregroundStyle(color)
                .background(
                    color.opacity(result.band == .unlikely ? 0.1 : 0.14),
                    in: RoundedRectangle(cornerRadius: wraps ? 10 : 100, style: .continuous)
                )
        }
    }
}

/// The band, and the reason line under it, as the set page's between line draws them: the line has the row's
/// whole width and takes up to `lines` lines (two by default, whatever the device: on a wide row it fits in
/// one; Jot gives it three), ending in an ellipsis past that. Read by VoiceOver as one element.
struct MixCheckSummary: View {
    let result: MixCheckResult
    let from: Song
    let to: Song
    var lines = 2

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let line = MixCheckText.line(result, from: from, to: to)
        VStack(alignment: .leading, spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 3) {
            MixBandBadge(result: result)
            MixCheckReason(line: line, lines: lines)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: MixCheckText.spoken(result, from: from, to: to)))
    }
}

/// The reason line: a caption in `ink2`, up to `lines` lines (at least three at accessibility sizes). It
/// asks for its full height, so a row that proposes one line's height can't clip it to one (desk
/// 2026-11-18-mixcheck: the set page and Jot drew one line of two).
struct MixCheckReason: View {
    let line: String
    var lines = 2

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Text(verbatim: line)
            .font(.caption)
            .setSecondaryText()
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? max(3, lines) : lines)
            .truncationMode(.tail)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A row's mark in the Library's Fits filter, after the artist: the band's capsule, or for a proven link its
/// flames (its status, "Idea", while it has none).
struct LibraryFitMark: View {
    let result: MixCheckResult

    var body: some View {
        if result.band == .proven, let transition = result.transition {
            if transition.rating.value > 0 {
                Flames(transition.rating.value)
            } else {
                Text(verbatim: MapText.status(transition))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color.ink2)
                    .lineLimit(1)
                    .fixedSize()
            }
        } else {
            MixBandBadge(result: result)
        }
    }
}
