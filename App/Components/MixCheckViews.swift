import Foundation
import StarhopCore
import SwiftUI

/// The mix check in words (docs/spec/mix-check.md): the band ("Should work", "Needs a trick: key shift") and
/// one plain line of reasons ("126 to 128 BPM (+1.6%), 8A to 9A, energy up one"). Suggestions are hints,
/// never verdicts, so they stay small and quiet: a caption, a capsule in the band's colour, and the words
/// always carry the meaning (art-bar rule 10).
enum MixCheckText {
    /// The band's words, with the trick for "Needs a trick". Nil for proven and unknown pairs, which say
    /// nothing here.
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
        case .hard: .mixcheckBandHard
        case .unlikely: .mixcheckBandUnlikely
        case .proven, .unknown: nil
        }
    }

    /// The band's colour: green, amber, rose; Unlikely is never suggested, so it has none.
    static func color(_ band: MixBand) -> Color {
        switch band {
        case .shouldWork: .bandGood
        case .needsTrick: .bandTrick
        case .hard: .bandHard
        case .proven: .goldText
        case .unlikely, .unknown: .ink2
        }
    }

    /// "126 to 128 BPM (+1.6%), 8A to 9A, energy up one", with "works if you pitch Ritual down a semitone"
    /// when a shift wins and "based on tempo and key only" when something's missing.
    static func line(_ result: MixCheckResult, from: Song, to: Song) -> String {
        let reasons = result.reasons
        var parts: [String] = []
        if let tempo = reasons.tempo {
            let a = BPMText.format(tempo.fromBPM)
            let b = BPMText.format(tempo.toBPM)
            let change = percent(tempo)
            switch tempo.multiplier {
            case .single: parts.append(String(localized: .mixcheckReasonTempo(a, b, change)))
            case .double: parts.append(String(localized: .mixcheckReasonTempoDouble(a, b, change)))
            case .half: parts.append(String(localized: .mixcheckReasonTempoHalf(a, b, change)))
            }
        }
        if let key = reasons.key {
            let a = KeyName.code(key.from)
            if key.isPlayedKey, let own = to.effectiveKey, own != key.to {
                parts.append(String(localized: .mixcheckReasonKeysPlayed(a, KeyName.code(own), KeyName.code(key.to))))
            } else if key.from == key.to {
                parts.append(String(localized: .mixcheckReasonSameKey(a)))
            } else {
                parts.append(String(localized: .mixcheckReasonKeys(a, KeyName.code(key.to))))
            }
        }
        if let energy = reasons.energy {
            let step = energy.step
            if step == 0 {
                parts.append(String(localized: .mixcheckReasonEnergySame))
            } else {
                let amount = spelled(abs(step))
                parts.append(String(localized: step > 0 ? .mixcheckReasonEnergyUp(amount) : .mixcheckReasonEnergyDown(amount)))
            }
        }
        if let shift = reasons.key?.shift, shift != 0 {
            let title = to.display.title
            switch shift {
            case -1: parts.append(String(localized: .mixcheckShiftDownOne(title)))
            case 1: parts.append(String(localized: .mixcheckShiftUpOne(title)))
            case ..<0: parts.append(String(localized: .mixcheckShiftDownTwo(title)))
            default: parts.append(String(localized: .mixcheckShiftUpTwo(title)))
            }
        }
        if let style = style(result) {
            // When genre and era are what hold a pair back from the band above, say so: first, when they're
            // the whole reason it needs a trick; last otherwise.
            if result.band == .needsTrick, result.trick == nil {
                parts.insert(style, at: 0)
            } else {
                parts.append(style)
            }
        }
        if reasons.isPartial, let basis = basis(reasons) {
            parts.append(String(localized: basis))
        }
        let line = parts.joined(separator: ", ")
        return line.prefix(1).uppercased() + line.dropFirst()
    }

    /// "another genre, 10 years apart", for a pair in Needs a trick or Hard whose genre and era score under
    /// 0.5; a gap under five years isn't worth a word.
    private static func style(_ result: MixCheckResult) -> String? {
        guard result.band == .needsTrick || result.band == .hard, let genre = result.reasons.genre, genre.score < 0.5 else {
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

/// The band as a capsule, the chips' size and shape: "Should work" in green on a green wash.
struct MixBandBadge: View {
    let result: MixCheckResult

    var body: some View {
        if let title = MixCheckText.band(result) {
            let color = MixCheckText.color(result.band)
            Text(title)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .foregroundStyle(color)
                .background(color.opacity(result.band == .unlikely ? 0.1 : 0.14), in: Capsule())
        }
    }
}

/// The band, and the reason line under it, as the set page's between line draws them: the line has the row's
/// whole width, ending in an ellipsis when it runs out of room (wrapping at accessibility sizes). Read by
/// VoiceOver as one element.
struct MixCheckSummary: View {
    let result: MixCheckResult
    let from: Song
    let to: Song

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let line = MixCheckText.line(result, from: from, to: to)
        VStack(alignment: .leading, spacing: dynamicTypeSize.isAccessibilitySize ? 4 : 3) {
            MixBandBadge(result: result)
            reason(line)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: MixCheckText.spoken(result, from: from, to: to)))
    }

    private func reason(_ line: String) -> some View {
        Text(verbatim: line)
            .font(.caption)
            .foregroundStyle(Color.ink2)
            // Two lines on iPhone, where one truncated the reasons; one on iPad and the Mac, where it fits
            // (desk 2026-11-17-full-songs ruling). Booth's cards keep their own one line.
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : (MapDevice.current == .phone ? 2 : 1))
            .truncationMode(.tail)
    }
}
