import Foundation

/// What the set page's flow chart draws (docs/design/m1-screens.md, "The flow chart"): for each song in
/// order, its energy, tempo and key, and where each lands on the chart. Pure data, no drawing.
///
/// - **Position.** Songs are evenly spaced; `positionDomain` leaves half a slot of room at each end.
/// - **Energy** is 1 to 10, `Point.fraction` 0 to 1 up the plot.
/// - **Tempo** has its own scale, the web's: the set's lowest BPM minus 4 up to its highest plus 4
///   (`bpmRange`), so a set at 120 to 128 fills the plot as fully as one at 90 to 150.
/// - **Missing values** are skipped, never drawn as zero. A song with no energy, tempo or key simply has no
///   mark for it; a line breaks there (`energyRuns`, `tempoRuns`) rather than running through a made-up
///   value.
///
/// The values are the song's effective ones: the user's override, then the resolved value.
public struct SetFlow: Sendable, Hashable {
    /// One song's place in the set, with whichever of its three values it has.
    public struct Slot: Sendable, Hashable, Identifiable {
        /// Where the song sits, from 0. The same song twice in a set is two slots.
        public let position: Int
        public let songID: String
        public let energy: Int?
        public let bpm: Double?
        public let key: MusicalKey?

        public var id: Int { position }
    }

    /// A mark on the energy or tempo line.
    public struct Point: Sendable, Hashable, Identifiable {
        public let position: Int
        /// The energy (1 to 10) or the BPM, as the song has it.
        public let value: Double
        /// Where it sits on its own scale, 0 at the bottom of the plot and 1 at the top.
        public let fraction: Double

        public var id: Int { position }
    }

    /// Songs next to each other that all have the value: one unbroken stretch of a line. A song without the
    /// value ends a run, so the line leaves a gap there.
    public struct Run: Sendable, Hashable, Identifiable {
        public let points: [Point]

        /// The first point's position, which no other run in the same line shares.
        public var id: Int { points[0].position }
    }

    /// The energy scale, as the energy meter draws it.
    public static let energyRange = 1...10
    /// How far past the set's slowest and fastest songs the tempo scale reaches (the web's 4).
    public static let bpmPadding = 4.0
    /// The tempo scale when no song has a tempo (the web's 100 to 140). Nothing draws on it.
    public static let fallbackBPMRange = 100.0...140.0

    /// Every song in the set, in order, with a slot each.
    public let slots: [Slot]

    public init(songs: [Song]) {
        slots = songs.enumerated().map { position, song in
            Slot(
                position: position,
                songID: song.id,
                // Zero and below aren't values: 0 means "not set", as the web's `energies[i] &&` reads it.
                energy: song.effectiveEnergy.flatMap { $0 > 0 ? $0 : nil },
                bpm: song.effectiveBPM.flatMap { $0.isFinite && $0 > 0 ? $0 : nil },
                key: song.effectiveKey
            )
        }
    }

    public var count: Int { slots.count }

    /// The x range to plot over: half a slot before the first song and after the last, with song `n` at `n`.
    public var positionDomain: ClosedRange<Double> {
        -0.5...(Double(max(count, 1)) - 0.5)
    }

    /// The tempo scale: the lowest BPM minus 4 to the highest plus 4, or 100 to 140 with none.
    public var bpmRange: ClosedRange<Double> {
        let values = slots.compactMap(\.bpm)
        guard let low = values.min(), let high = values.max() else { return Self.fallbackBPMRange }
        return (low - Self.bpmPadding)...(high + Self.bpmPadding)
    }

    public var hasEnergy: Bool { slots.contains { $0.energy != nil } }
    public var hasTempo: Bool { slots.contains { $0.bpm != nil } }

    /// Whether the chart has anything to draw: two or more songs, and an energy or a tempo to plot. With one
    /// song or none there's no flow (the set page shows no chart), and a set whose songs have neither number
    /// has only keys to show, which isn't a chart.
    public var isChartable: Bool {
        count >= 2 && (hasEnergy || hasTempo)
    }

    /// One mark per song that has an energy, in order.
    public var energyPoints: [Point] {
        slots.compactMap { slot in
            slot.energy.map { Point(position: slot.position, value: Double($0), fraction: energyFraction($0)) }
        }
    }

    /// One mark per song that has a tempo, in order.
    public var tempoPoints: [Point] {
        let range = bpmRange
        return slots.compactMap { slot in
            slot.bpm.map { Point(position: slot.position, value: $0, fraction: Self.fraction(of: $0, in: range)) }
        }
    }

    public var energyRuns: [Run] { Self.runs(energyPoints) }
    public var tempoRuns: [Run] { Self.runs(tempoPoints) }

    /// The slots that have a key, in order: where the badges (or dots) go.
    public var keyedSlots: [Slot] {
        slots.filter { $0.key != nil }
    }

    /// An energy on its scale, 0 to 1. Energy 1 is the bottom and 10 the top, and a value past either end
    /// stops at it.
    public func energyFraction(_ energy: Int) -> Double {
        let low = Double(Self.energyRange.lowerBound), high = Double(Self.energyRange.upperBound)
        return Self.clamped((Double(energy) - low) / (high - low))
    }

    /// A tempo on `bpmRange`, 0 to 1.
    public func tempoFraction(_ bpm: Double) -> Double {
        Self.fraction(of: bpm, in: bpmRange)
    }

    // MARK: - Working out

    /// The web's `(b - bMin) / max(1, bMax - bMin)`. The padding makes the span at least 8, so the `max(1, …)`
    /// never bites with a real range, but it keeps the arithmetic safe.
    private static func fraction(of value: Double, in range: ClosedRange<Double>) -> Double {
        clamped((value - range.lowerBound) / max(1, range.upperBound - range.lowerBound))
    }

    private static func clamped(_ fraction: Double) -> Double {
        min(max(fraction, 0), 1)
    }

    /// Splits `points` wherever a position is skipped.
    private static func runs(_ points: [Point]) -> [Run] {
        var runs: [Run] = []
        var current: [Point] = []
        for point in points {
            if let last = current.last, point.position != last.position + 1 {
                runs.append(Run(points: current))
                current = []
            }
            current.append(point)
        }
        if !current.isEmpty { runs.append(Run(points: current)) }
        return runs
    }
}
