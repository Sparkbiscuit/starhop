import Foundation
import StarhopCore

/// Could Work (docs/design/booth.md, Predicted under proven) from the Mix check engine
/// (StarhopCore/MixCheck): the songs it suggests after Now, in the order it ships with
/// (`MixCheck.shippedRanking`: the baseline's order, labelled with the mix check's bands), without
/// Unlikely, and at most five. Booth writes its own words for the band and the one line of reasons; the
/// Mix check's other surfaces (the set page, Jot, Try Next) come separately.
enum BoothMixCheck {
    /// The context for pairs after Now: the saved transitions, and inside a set, the energy slope at Now's
    /// place in it.
    static func context(graph: TransitionGraph, setlist: Setlist?, nowIndex: Int?) -> MixCheck.Context {
        var context = MixCheck.Context(graph: graph)
        if let setlist, let nowIndex, setlist.items.count > 1 {
            context.energySlope = MixCheck.setSlope(at: nowIndex, count: setlist.items.count, energyShape: setlist.energyShape)
        }
        return context
    }

    /// Could Work's cards, from `candidates` (the plan's pool, which already leaves out Now, Up Next, the
    /// set's next song, Proven and every song played tonight).
    ///
    /// Hard comes last, and only to fill what Should work, Needs a trick and Worth a try leave empty: "Hard"
    /// under the heading "Could work" contradicted its own badge (usability-2, 8).
    static func couldWork(after now: Song, candidates: [Song], context: MixCheck.Context) -> [BoothPrediction] {
        let ranked = MixCheck.suggestions(after: now, among: candidates, limit: .max, context: context)
        let better = ranked.lazy.filter { $0.result.band != .hard }
        let hard = ranked.lazy.filter { $0.result.band == .hard }
        return (Array(better.prefix(BoothPlan.couldWorkLimit)) + Array(hard.prefix(BoothPlan.couldWorkLimit)))
            .prefix(BoothPlan.couldWorkLimit)
            .compactMap { prediction(songID: $0.song.id, $0.result) }
    }

    /// One pair's band and line, for an untried Up Next. Nil when the check has nothing to show (unknown,
    /// unlikely, or proven).
    static func check(from now: Song, to next: Song, context: MixCheck.Context) -> BoothPrediction? {
        prediction(songID: next.id, MixCheck.check(from: now, to: next, context: context))
    }

    static func prediction(songID: String, _ result: MixCheckResult) -> BoothPrediction? {
        let band: (word: String, color: BoothPrediction.BandColor)
        switch result.band {
        case .shouldWork: band = (String(localized: .boothMixShouldWork), .good)
        case .needsTrick: band = (String(localized: .boothMixNeedsTrick), .trick)
        // No trick to name: genre and era, or an unsure key, hold it back (desk 2026-11-18-mixcheck).
        case .worthATry: band = (String(localized: .boothMixWorthATry), .trick)
        case .hard: band = (String(localized: .boothMixHard), .hard)
        case .proven, .unlikely, .unknown: return nil
        }
        return BoothPrediction(songID: songID, band: band.word, bandColor: band.color, reason: reasonLine(result))
    }

    /// "126 to 128 BPM (+1.6%), 8A to 9A, energy up one"; for Needs a trick the trick leads, "works if you
    /// pitch it down a semitone, 126 to 128 BPM…", since the line is cut to one and the trick is what you
    /// need to know (usability-2, 8, addendum; Mix check's should-fix 2).
    static func reasonLine(_ result: MixCheckResult) -> String {
        var parts: [String] = []
        if result.band == .needsTrick, let trick = trickLine(result) {
            parts.append(trick)
        }
        let reasons = result.reasons
        if let tempo = reasons.tempo {
            var line = String(localized: .boothMixTempo(bpm(tempo.fromBPM), bpm(tempo.toBPM), percent(tempo.percent)))
            switch tempo.multiplier {
            case .single: break
            case .half: line += ", " + String(localized: .boothMixHalfTime)
            case .double: line += ", " + String(localized: .boothMixDoubleTime)
            }
            parts.append(line)
        }
        if let key = reasons.key {
            parts.append(String(localized: .boothMixKey(KeyName.code(key.from), KeyName.code(key.to))))
        }
        if let energy = reasons.energy {
            let step = energy.step
            if step > 0 {
                parts.append(String(localized: .boothMixEnergyUp(spelled(step))))
            } else if step < 0 {
                parts.append(String(localized: .boothMixEnergyDown(spelled(-step))))
            } else {
                parts.append(String(localized: .boothMixEnergySame))
            }
        }
        if result.reasons.key?.isEstimated == true {
            parts.append(String(localized: .boothMixKeysEstimated))
        }
        return parts.joined(separator: ", ")
    }

    private static func trickLine(_ result: MixCheckResult) -> String? {
        switch result.trick {
        case .keyShift:
            guard let shift = result.reasons.key?.shift, shift != 0 else { return nil }
            switch shift {
            case 1: return String(localized: .boothMixShiftUp1)
            case 2...: return String(localized: .boothMixShiftUp2)
            case -1: return String(localized: .boothMixShiftDown1)
            default: return String(localized: .boothMixShiftDown2)
            }
        case .pitch: return String(localized: .boothMixTrickPitch)
        case .cut: return String(localized: .boothMixTrickCut)
        case nil: return nil
        }
    }

    /// Whole, as Booth's rows show them ("112 to 99 BPM (−11.9%)"); the percent keeps its decimal.
    private static func bpm(_ value: Double) -> String {
        BPMText.whole(value)
    }

    /// "+1.6%", "−2%", "0%".
    private static func percent(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        let magnitude = abs(rounded).formatted(.number.precision(.fractionLength(0...1)))
        if rounded > 0 { return "+\(magnitude)%" }
        if rounded < 0 { return "\u{2212}\(magnitude)%" }
        return "0%"
    }

    /// "one", "two": the energy step in words, as the spec's line has it.
    private static func spelled(_ value: Int) -> String {
        NumberFormatter.localizedString(from: NSNumber(value: value), number: .spellOut)
    }
}
