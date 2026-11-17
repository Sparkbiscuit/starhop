import Foundation
import Testing
@testable import StarhopCore

@Suite("SetFlow")
struct SetFlowTests {
    private static let date = Date(timeIntervalSince1970: 0)

    private static func song(
        _ title: String, bpm: Double? = nil, key: String? = nil, energy: Int? = nil,
        bpmOverride: Double? = nil, energyOverride: Int? = nil
    ) -> Song {
        Song(
            id: "am:\(title)",
            title: title,
            artist: "Artist",
            bpm: bpm.map { ResolvedValue(value: $0, source: .web, confidence: 1, date: date) },
            key: key.flatMap(Camelot.parseKey).map { ResolvedValue(value: $0, source: .web, confidence: 1, date: date) },
            energy: energy.map { ResolvedValue(value: $0, source: .web, confidence: 1, date: date) },
            bpmOverride: bpmOverride,
            energyOverride: energyOverride,
            addedAt: date
        )
    }

    private static func code(_ key: MusicalKey?) -> String? {
        key.map { Camelot.toCamelot($0).code }
    }

    // MARK: - Points

    @Test("Energy and tempo points skip songs with no energy or no tempo, and keep their positions")
    func pointsSkipMissing() {
        let flow = SetFlow(songs: [
            Self.song("A", bpm: 120, energy: 4),
            Self.song("B", bpm: 124),
            Self.song("C", energy: 8),
            Self.song("D"),
            Self.song("E", bpm: 128, energy: 6),
        ])
        #expect(flow.count == 5)
        #expect(flow.energyPoints.map(\.position) == [0, 2, 4])
        #expect(flow.energyPoints.map(\.value) == [4, 8, 6])
        #expect(flow.tempoPoints.map(\.position) == [0, 1, 4])
        #expect(flow.tempoPoints.map(\.value) == [120, 124, 128])
        #expect(flow.slots.count == 5)
    }

    @Test("A zero energy or tempo is no value, so no mark is drawn at the bottom")
    func zeroIsMissing() {
        let flow = SetFlow(songs: [
            Self.song("A", bpm: 0, energy: 0),
            Self.song("B", bpm: 120, energy: 5),
            Self.song("C", bpm: -3, energy: -1),
        ])
        #expect(flow.slots.map(\.energy) == [nil, 5, nil])
        #expect(flow.slots.map(\.bpm) == [nil, 120, nil])
        #expect(flow.energyPoints.map(\.position) == [1])
        #expect(flow.tempoPoints.map(\.position) == [1])
        #expect(flow.bpmRange == 116...124)
    }

    @Test("The user's override wins over the resolved value, as everywhere else")
    func overridesWin() {
        let flow = SetFlow(songs: [Self.song("A", bpm: 120, energy: 4, bpmOverride: 126, energyOverride: 9)])
        #expect(flow.slots[0].bpm == 126)
        #expect(flow.slots[0].energy == 9)
    }

    @Test("Energy 1 is the bottom of the plot and 10 the top, and a value past either end stops there")
    func energyFractions() {
        let flow = SetFlow(songs: [Self.song("A", energy: 1), Self.song("B", energy: 10), Self.song("C", energy: 6), Self.song("D", energy: 12)])
        #expect(flow.energyPoints.map(\.fraction) == [0, 1, 5.0 / 9.0, 1])
        #expect(flow.energyFraction(0) == 0)
    }

    // MARK: - The BPM range

    @Test("The BPM range is the lowest tempo minus 4 to the highest plus 4, as the web pads it")
    func bpmRangePads() {
        // web/src/views/SetsView.tsx: bMin = min(bv) - 4, bMax = max(bv) + 4.
        let flow = SetFlow(songs: [Self.song("A", bpm: 124), Self.song("B", bpm: 98.7), Self.song("C", bpm: 130.5), Self.song("D")])
        #expect(flow.bpmRange.lowerBound == 98.7 - 4)
        #expect(flow.bpmRange.upperBound == 130.5 + 4)
    }

    @Test("Tempos land on the padded range as the web's yB does")
    func tempoFractions() {
        // 116 to 132: span 16. (b - 116) / 16.
        let flow = SetFlow(songs: [Self.song("A", bpm: 120), Self.song("B", bpm: 128), Self.song("C", bpm: 124)])
        #expect(flow.bpmRange == 116...132)
        #expect(flow.tempoPoints.map(\.fraction) == [0.25, 0.75, 0.5])
        #expect(flow.tempoFraction(116) == 0)
        #expect(flow.tempoFraction(132) == 1)
        // The slowest and fastest never touch the edges.
        #expect(flow.tempoPoints.allSatisfy { $0.fraction > 0 && $0.fraction < 1 })
    }

    @Test("One tempo sits in the middle of a range of 8, not at an edge")
    func singleTempo() {
        let flow = SetFlow(songs: [Self.song("A", bpm: 124), Self.song("B")])
        #expect(flow.bpmRange == 120...128)
        #expect(flow.tempoPoints.map(\.fraction) == [0.5])
    }

    @Test("With no tempo at all the range is the web's 100 to 140 and nothing draws on it")
    func noTempo() {
        let flow = SetFlow(songs: [Self.song("A", energy: 5), Self.song("B", energy: 7)])
        #expect(flow.bpmRange == 100...140)
        #expect(flow.tempoPoints.isEmpty)
        #expect(flow.tempoRuns.isEmpty)
        #expect(!flow.hasTempo)
        #expect(flow.hasEnergy)
    }

    // MARK: - One song and no songs

    @Test("One song has a slot and its marks, but no flow to draw")
    func oneSong() {
        let flow = SetFlow(songs: [Self.song("A", bpm: 124, key: "8A", energy: 6)])
        #expect(flow.count == 1)
        #expect(flow.slots.map(\.songID) == ["am:A"])
        #expect(flow.energyPoints.count == 1)
        #expect(flow.tempoPoints.count == 1)
        #expect(flow.keyedSlots.count == 1)
        #expect(flow.positionDomain == -0.5...0.5)
        #expect(!flow.isChartable)
    }

    @Test("No songs is empty, with a usable range, and no flow to draw")
    func noSongs() {
        let flow = SetFlow(songs: [])
        #expect(flow.count == 0)
        #expect(flow.slots.isEmpty)
        #expect(flow.energyPoints.isEmpty)
        #expect(flow.tempoPoints.isEmpty)
        #expect(flow.energyRuns.isEmpty)
        #expect(flow.tempoRuns.isEmpty)
        #expect(flow.keyedSlots.isEmpty)
        #expect(flow.bpmRange == 100...140)
        #expect(flow.positionDomain == -0.5...0.5)
        #expect(!flow.isChartable)
    }

    @Test("Two songs are a chart when either has a number to plot, and not when only keys are known")
    func chartable() {
        #expect(SetFlow(songs: [Self.song("A", energy: 5), Self.song("B")]).isChartable)
        #expect(SetFlow(songs: [Self.song("A"), Self.song("B", bpm: 120)]).isChartable)
        #expect(!SetFlow(songs: [Self.song("A", key: "8A"), Self.song("B", key: "9A")]).isChartable)
        #expect(!SetFlow(songs: [Self.song("A"), Self.song("B")]).isChartable)
    }

    // MARK: - Position and keys

    @Test("Songs are evenly spaced with half a slot of room at each end")
    func positionDomain() {
        let flow = SetFlow(songs: (0..<5).map { Self.song("S\($0)", energy: 5) })
        #expect(flow.positionDomain == -0.5...4.5)
        #expect(SetFlow(songs: [Self.song("A", energy: 5), Self.song("B", energy: 5)]).positionDomain == -0.5...1.5)
    }

    @Test("Keys keep the set's order, not the wheel's, and a song with no key has none")
    func keyOrderKept() {
        let flow = SetFlow(songs: [
            Self.song("A", key: "12B"), Self.song("B"), Self.song("C", key: "2A"), Self.song("D", key: "1A"), Self.song("E", key: "12B"),
        ])
        #expect(flow.slots.map { Self.code($0.key) } == ["12B", nil, "2A", "1A", "12B"])
        #expect(flow.keyedSlots.map(\.position) == [0, 2, 3, 4])
        #expect(flow.keyedSlots.compactMap { Self.code($0.key) } == ["12B", "2A", "1A", "12B"])
    }

    @Test("The same song twice in a set is two slots, in the order it was added")
    func repeatedSong() {
        let a = Self.song("A", bpm: 120, energy: 4)
        let flow = SetFlow(songs: [a, Self.song("B", bpm: 124, energy: 6), a])
        #expect(flow.slots.map(\.songID) == ["am:A", "am:B", "am:A"])
        #expect(flow.slots.map(\.id) == [0, 1, 2])
        #expect(flow.energyPoints.map(\.position) == [0, 1, 2])
    }

    // MARK: - Runs

    @Test("A song without a value breaks the line: runs are the stretches either side of it")
    func runsBreakAtGaps() {
        let flow = SetFlow(songs: [
            Self.song("A", energy: 4), Self.song("B", energy: 5), Self.song("C"), Self.song("D", energy: 7), Self.song("E"), Self.song("F", energy: 9),
        ])
        #expect(flow.energyRuns.map { $0.points.map(\.position) } == [[0, 1], [3], [5]])
        #expect(flow.energyRuns.map(\.id) == [0, 3, 5])
    }

    @Test("With every value present there is one run, and the runs of energy and tempo are independent")
    func runsPerLine() {
        let flow = SetFlow(songs: [
            Self.song("A", bpm: 120, energy: 4), Self.song("B", energy: 5), Self.song("C", bpm: 124, energy: 6),
        ])
        #expect(flow.energyRuns.map { $0.points.map(\.position) } == [[0, 1, 2]])
        #expect(flow.tempoRuns.map { $0.points.map(\.position) } == [[0], [2]])
    }

    @Test("Thirty songs make thirty slots and every point sits inside the plot")
    func thirtySongs() {
        let songs = (0..<30).map { Self.song("S\($0)", bpm: 100 + Double($0 * 2), key: "8A", energy: $0 % 10 + 1) }
        let flow = SetFlow(songs: songs)
        #expect(flow.count == 30)
        #expect(flow.isChartable)
        #expect(flow.energyRuns.count == 1)
        #expect(flow.tempoRuns.count == 1)
        #expect(flow.bpmRange == 96...162)
        #expect((flow.energyPoints + flow.tempoPoints).allSatisfy { (0...1).contains($0.fraction) })
        #expect(flow.keyedSlots.count == 30)
    }
}
