import Foundation
import Testing
@testable import StarhopCore

/// JSON helpers shared by the model tests.
enum JSON {
    static func encode(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ text: String) throws -> T {
        try JSONDecoder().decode(type, from: Data(text.utf8))
    }

    static func roundTrip<T: Codable>(_ value: T) throws -> T {
        try JSONDecoder().decode(T.self, from: try JSONEncoder().encode(value))
    }
}

@Suite("Musical keys")
struct MusicalKeyTests {
    @Test("Encodes in the web's shape")
    func webShape() throws {
        let aMinor = MusicalKey(tonic: 9, mode: .minor)
        #expect(try JSON.encode(aMinor) == #"{"mode":"minor","tonic":9}"#)
        #expect(try JSON.decode(MusicalKey.self, #"{"tonic":0,"mode":"major"}"#) == MusicalKey(tonic: 0, mode: .major))
    }

    @Test("Code wraps the tonic into 0...11")
    func wraps() {
        #expect(MusicalKey(tonic: 12, mode: .major).tonic == 0)
        #expect(MusicalKey(tonic: -1, mode: .minor).tonic == 11)
        #expect(MusicalKey(tonic: 9 + 7, mode: .minor).tonic == 4)
    }

    @Test("Decoding rejects a tonic outside 0...11", arguments: [12, -1, 99])
    func strictDecoding(tonic: Int) {
        #expect(throws: DecodingError.self) {
            try JSON.decode(MusicalKey.self, #"{"tonic":\#(tonic),"mode":"major"}"#)
        }
    }

    @Test("Decoding rejects an unknown mode")
    func unknownMode() {
        #expect(throws: DecodingError.self) {
            try JSON.decode(MusicalKey.self, #"{"tonic":3,"mode":"dorian"}"#)
        }
    }
}

@Suite("Key notation")
struct KeyNotationTests {
    @Test("Raw values match the web's")
    func rawValues() {
        #expect(KeyNotation.allCases.map(\.rawValue) == ["camelot", "open", "musical"])
    }
}

@Suite("Ratings")
struct RatingTests {
    @Test("Clamps into 0...5")
    func clamps() {
        #expect(Rating(7).value == 5)
        #expect(Rating(-2).value == 0)
        #expect(Rating(3).value == 3)
    }

    @Test("Encodes as a bare number and decodes the web's numbers")
    func coding() throws {
        #expect(try JSON.encode(Rating(4)) == "4")
        #expect(try JSON.decode(Rating.self, "4") == 4)
        #expect(try JSON.decode(Rating.self, "3.6") == 4)
        #expect(try JSON.decode(Rating.self, "9") == 5)
        #expect(try JSON.decode(Rating.self, "1e300") == 5)
    }

    @Test("A merge keeps the higher rating")
    func merge() {
        #expect(max(Rating(2), Rating(4)) == 4)
    }
}

@Suite("Value sources and resolved values")
struct ResolvedValueTests {
    let date = Date(timeIntervalSince1970: 1_763_164_800)  // 2025-11-15

    @Test("Tiers follow bpm-key.md, best first")
    func tiers() {
        #expect(ValueSource.user.tier == 0)
        for source in [ValueSource.djay, .rekordbox, .mixedInKey, .traktor, .serato, .engineDJ] {
            #expect(source.tier == 1)
            #expect(source.isDJSoftware)
        }
        #expect(ValueSource.community.tier == 2)
        #expect(ValueSource.fullTrackAnalysis.tier == 2)
        #expect(ValueSource.fileTags.tier == 3)
        #expect(ValueSource.musicApp.tier == 3)
        #expect(ValueSource.getSongBPM.tier == 4)
        #expect(ValueSource.previewEstimate.tier == 4)
        #expect(!ValueSource.previewEstimate.isDJSoftware)
    }

    @Test("Web bundle values rank below a full-track analysis and above a preview estimate")
    func webTier() {
        #expect(ValueSource.web.tier > ValueSource.fullTrackAnalysis.tier)
        #expect(ValueSource.web.tier < ValueSource.previewEstimate.tier)
    }

    @Test("Clamps the confidence and keeps at most three candidates")
    func invariants() {
        let bpm = ResolvedValue(value: 124.0, source: .djay, confidence: 1.7, candidates: [124, 62, 248, 93], date: date)
        #expect(bpm.confidence == 1)
        #expect(bpm.candidates == [124, 62, 248])
        #expect(ResolvedValue(value: 1, source: .web, confidence: -0.2, date: date).confidence == 0)
        #expect(ResolvedValue(value: 1, source: .web, confidence: .nan, date: date).confidence == 0)
    }

    @Test("Decoding keeps the same promises")
    func decodedInvariants() throws {
        let text = #"{"value":{"tonic":9,"mode":"minor"},"source":"previewEstimate","confidence":3,"#
            + #""candidates":[{"tonic":9,"mode":"minor"},{"tonic":0,"mode":"major"},{"tonic":4,"mode":"minor"},{"tonic":2,"mode":"minor"}],"date":0}"#
        let key = try JSON.decode(ResolvedValue<MusicalKey>.self, text)
        #expect(key.value == MusicalKey(tonic: 9, mode: .minor))
        #expect(key.source == .previewEstimate)
        #expect(key.confidence == 1)
        #expect(key.candidates.count == 3)
    }

    @Test("Round-trips through JSON")
    func roundTrip() throws {
        let energy = ResolvedValue(value: 7, source: .fullTrackAnalysis, confidence: 0.55, candidates: [7, 6], date: date)
        #expect(try JSON.roundTrip(energy) == energy)
    }
}

@Suite("Transition status")
struct TransitionStatusTests {
    @Test("Ordered idea, heard, tested, played")
    func order() {
        #expect(TransitionStatus.allCases.sorted() == [.idea, .heard, .tested, .played])
        #expect(TransitionStatus.idea < .heard)
        #expect(TransitionStatus.heard < .tested)
        #expect(TransitionStatus.tested < .played)
    }

    @Test("Never moves backwards", arguments: TransitionStatus.allCases, TransitionStatus.allCases)
    func neverBackwards(current: TransitionStatus, incoming: TransitionStatus) {
        let merged = current.advanced(to: incoming)
        #expect(merged >= current)
        #expect(merged >= incoming)
        #expect(merged == current || merged == incoming)
    }

    @Test("Raw values are the stored names")
    func rawValues() {
        #expect(TransitionStatus.allCases.map(\.rawValue) == ["idea", "heard", "tested", "played"])
        #expect(TransitionKind.allCases.map(\.rawValue) == ["transition", "mashup"])
        #expect(Technique.allCases.map(\.rawValue) == ["blend", "cut", "echo", "filter", "loop", "drop", "acapella", "spinback"])
        #expect(TransitionSource.allCases.map(\.rawValue)
            == ["manual", "notes", "djayHistory", "rekordboxHistory", "playlistOrder", "shazam"])
    }

    @Test("Cuts, drops and spinbacks mask a key clash")
    func masksKeyClash() {
        #expect(Technique.allCases.filter(\.masksKeyClash) == [.cut, .drop, .spinback])
    }
}
