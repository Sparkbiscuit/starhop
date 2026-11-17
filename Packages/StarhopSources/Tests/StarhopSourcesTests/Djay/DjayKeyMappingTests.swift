import StarhopCore
import Testing
@testable import StarhopSources

@Suite("djay key index (provisional)")
struct DjayKeyMappingTests {
    /// The whole provisional table, written out: index, tonic (0 = C), mode. If calibration changes it, this
    /// is the table to change with it.
    static let table: [(index: Int, tonic: Int, mode: MusicalKey.Mode, name: String)] = [
        (0, 0, .major, "C"), (1, 9, .minor, "Am"),
        (2, 1, .major, "Db"), (3, 10, .minor, "Bbm"),
        (4, 2, .major, "D"), (5, 11, .minor, "Bm"),
        (6, 3, .major, "Eb"), (7, 0, .minor, "Cm"),
        (8, 4, .major, "E"), (9, 1, .minor, "C#m"),
        (10, 5, .major, "F"), (11, 2, .minor, "Dm"),
        (12, 6, .major, "F#"), (13, 3, .minor, "Ebm"),
        (14, 7, .major, "G"), (15, 4, .minor, "Em"),
        (16, 8, .major, "Ab"), (17, 5, .minor, "Fm"),
        (18, 9, .major, "A"), (19, 6, .minor, "F#m"),
        (20, 10, .major, "Bb"), (21, 7, .minor, "Gm"),
        (22, 11, .major, "B"), (23, 8, .minor, "G#m"),
    ]

    @Test("The provisional table, index by index")
    func wholeTable() {
        let mapping = DjayKeyMapping.provisional
        #expect(Self.table.count == 24)
        for row in Self.table {
            #expect(mapping.key(forIndex: row.index) == MusicalKey(tonic: row.tonic, mode: row.mode), "index \(row.index) should be \(row.name)")
            #expect(mapping.index(of: MusicalKey(tonic: row.tonic, mode: row.mode)) == row.index)
        }
    }

    @Test("The spec's anchors: 0 = C, 2 = Db, 1 = Am, 13 = Ebm, 19 = F#m")
    func specAnchors() {
        let mapping = DjayKeyMapping.provisional
        #expect(mapping.key(forIndex: 0) == MusicalKey(tonic: 0, mode: .major))
        #expect(mapping.key(forIndex: 2) == MusicalKey(tonic: 1, mode: .major))
        #expect(mapping.key(forIndex: 1) == MusicalKey(tonic: 9, mode: .minor))
        #expect(mapping.key(forIndex: 13) == MusicalKey(tonic: 3, mode: .minor))
        #expect(mapping.key(forIndex: 19) == MusicalKey(tonic: 6, mode: .minor))
    }

    @Test("Each odd index is the relative minor of the major before it: the same Camelot number, A and B")
    func relativePairs() throws {
        let mapping = DjayKeyMapping.provisional
        for major in stride(from: 0, to: 24, by: 2) {
            let majorKey = try #require(mapping.key(forIndex: major))
            let minorKey = try #require(mapping.key(forIndex: major + 1))
            #expect(majorKey.mode == .major && minorKey.mode == .minor)
            #expect((minorKey.tonic + 3) % 12 == majorKey.tonic)
            #expect(Camelot.toCamelot(majorKey).number == Camelot.toCamelot(minorKey).number)
        }
    }

    @Test("It's flagged provisional and covers every key once")
    func flagged() {
        let mapping = DjayKeyMapping.provisional
        #expect(mapping.isProvisional)
        #expect(Set(mapping.keys).count == 24)
        #expect(mapping.name.hasPrefix("provisional"))
    }

    @Test("Indexes outside 0 to 23 have no key")
    func outOfRange() {
        #expect(DjayKeyMapping.provisional.key(forIndex: -1) == nil)
        #expect(DjayKeyMapping.provisional.key(forIndex: 24) == nil)
        #expect(DjayKeyMapping.provisional.key(forIndex: 255) == nil)
    }

    @Test("A replacement table must hold each key once")
    func replacementTables() {
        let keys = DjayKeyMapping.provisional.keys
        #expect(DjayKeyMapping(name: "short", isProvisional: false, keys: Array(keys.prefix(23))) == nil)
        #expect(DjayKeyMapping(name: "twice", isProvisional: false, keys: Array(keys.prefix(23)) + [keys[0]]) == nil)
        let calibrated = DjayKeyMapping(name: "calibrated", isProvisional: false, keys: keys.reversed())
        #expect(calibrated?.key(forIndex: 0) == keys[23])
        #expect(calibrated?.isProvisional == false)
    }
}
