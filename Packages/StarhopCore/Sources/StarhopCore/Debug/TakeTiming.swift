#if DEBUG
import Foundation

/// Converts the take director's beats to offsets from the first frame (docs/marketing/store/video.md).
public struct TakeTiming: Sendable {
    public let secondsPerBeat: Double
    public let lead: Double

    public init?(bpm: Double, lead: Double = 3) {
        let secondsPerBeat = 60 / bpm
        guard bpm > 0, secondsPerBeat.isFinite, secondsPerBeat > 0,
              lead.isFinite, lead >= 2 * secondsPerBeat else { return nil }
        self.secondsPerBeat = secondsPerBeat
        self.lead = lead
    }

    public func seconds(at beat: Double) -> Double { lead + beat * secondsPerBeat }
}

/// A line of the take director's script. Cues sharing a beat run in the order they were written.
public struct TakeCue<Action> {
    public let beat: Double
    public let action: Action

    public static func parse(_ script: String, action: (String) -> Action?) -> [Self]? {
        var cues: [Self] = []
        for line in script.split(whereSeparator: \.isNewline) {
            let fields = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard fields.count == 2,
                  let beat = Double(fields[0].trimmingCharacters(in: .whitespaces)),
                  beat.isFinite, beat >= 0, beat >= (cues.last?.beat ?? 0),
                  let command = action(fields[1].trimmingCharacters(in: .whitespaces)) else { return nil }
            cues.append(Self(beat: beat, action: command))
        }
        return cues.isEmpty ? nil : cues
    }
}
#endif
