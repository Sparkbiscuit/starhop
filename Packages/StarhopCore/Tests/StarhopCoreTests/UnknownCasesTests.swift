import Foundation
import Testing
@testable import StarhopCore

/// A newer build adds enum cases an older one hasn't seen; iCloud and backups bring them to the older one.
/// The record must still read, with the value it can understand.
@Suite("Cases from a newer build")
struct UnknownCasesTests {
    @Test("A BPM from a source this build doesn't know keeps its value and reads as of unknown origin")
    func unknownValueSource() throws {
        let text = #"{"value":124.5,"source":"tidalAnalysis","confidence":0.9,"candidates":[124.5],"date":1794774120000}"#
        let value = try BackupJSON.makeDecoder().decode(ResolvedValue<Double>.self, from: Data(text.utf8))
        #expect(value.value == 124.5)
        #expect(value.source == .web)
        #expect(value.source.tier == 3, "a preview estimate can't replace it")
        #expect(ValueSource.reading("djay") == .djay)
    }

    @Test("A song's origin of a kind or confidence this build doesn't know still reads")
    func unknownOrigin() throws {
        let text = #"{"kind":"tidalPlaylist","label":"Friday","confidence":"likely","alternatives":[]}"#
        let origin = try JSONDecoder().decode(SongOrigin.self, from: Data(text.utf8))
        #expect(origin.kind == .manual)
        #expect(origin.label == "Friday")
        #expect(origin.confidence == nil)
    }
}
