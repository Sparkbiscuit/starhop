import Foundation
import StarhopCore
import Testing
@testable import StarhopStore

/// How long applying one fetched batch takes over a 10,000-song library. It holds the database's one writer
/// for that long, and the app's edits are written on the main actor (`LibraryActions`), so a tap during a
/// first sync waits for it. A harness, not a gate: it prints and checks nothing, so it's off unless
/// `STARHOP_TIMING=1` is set:
///
///     STARHOP_TIMING=1 swift test -c release -Xswiftc -enable-testing --filter SyncApplyTiming
@Suite("Timing a fetched batch over a big library", .serialized, .enabled(if: ProcessInfo.processInfo.environment["STARHOP_TIMING"] != nil))
struct SyncApplyTimingTests {
    private func songs(_ count: Int, from start: Int = 0) -> [Song] {
        let epoch = Date(timeIntervalSince1970: 1_700_000_000)
        return (start..<(start + count)).map { n in
            Song(
                id: "am:\(1_000_000_000 + n)", title: "Crate Track \(n) (feat. Guest \(n % 97))", artist: "Crate Artist \(n % 640)",
                durationMs: 180_000 + n % 1_000, isrc: "USRC1\(String(format: "%07d", n))", appleMusicId: String(1_000_000_000 + n),
                genres: ["Dance"],
                bpm: ResolvedValue(value: 120 + Double(n % 20), source: .previewEstimate, confidence: 0.8, date: epoch),
                key: ResolvedValue(value: MusicalKey(tonic: n % 12, mode: n % 2 == 0 ? .major : .minor), source: .previewEstimate, confidence: 0.7, date: epoch),
                addedAt: epoch.addingTimeInterval(Double(n))
            )
        }
    }

    private func ms(_ duration: Duration) -> String {
        String(format: "%8.2f ms", Double(duration.components.attoseconds) / 1e15 + Double(duration.components.seconds) * 1e3)
    }

    @Test("Applying 400 new songs from iCloud to a library of 10,000 with 2,000 transitions")
    func applyingABatch() throws {
        let clock = ContinuousClock()
        let database = try StarhopDatabase.inMemory()
        let library = songs(10_000)
        try database.editor.addSongs(library)
        for n in 0..<2_000 {
            try database.transitions.save(Transition(from: library[n].id, to: library[n + 1].id, createdAt: Date(timeIntervalSince1970: 1_700_000_000)))
        }
        let context = SyncMergeContext(conflictCopyName: { $0 })
        for run in 0..<3 {
            let incoming = try songs(400, from: 20_000 + run * 400).map { song in
                SyncRecord(recordType: SyncRecordType.song.rawValue, recordName: song.id, fields: try SongRecord(song).syncFields())
            }
            let start = clock.now
            try database.sync.apply(incoming, context: context)
            print("TIMING apply(400 songs) over 10,000 (run \(run))            \(ms(clock.now - start))")
        }
        let touched = Set(library.prefix(400).map(\.id))
        for run in 0..<3 {
            let start = clock.now
            try database.writer.write { db in try SyncRepairs.foldDuplicates(db, among: touched, at: Date()) }
            print("TIMING   of which foldDuplicates (run \(run))                  \(ms(clock.now - start))")
        }
    }
}
