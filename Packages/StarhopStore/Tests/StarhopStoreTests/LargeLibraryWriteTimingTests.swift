import Foundation
import StarhopCore
import Testing
@testable import StarhopStore

/// How long adding songs takes over a 5,000-song library on disk (a WAL `DatabasePool`, as the app opens),
/// on the thread that asks, which in the app is the main actor (`LibraryActions`). A harness, not a gate: it
/// prints and checks nothing, so it's off unless `STARHOP_TIMING=1` is set:
///
///     STARHOP_TIMING=1 swift test -c release -Xswiftc -enable-testing --filter LargeLibraryWriteTiming
///
/// The database goes in the checkout's build/timing folder, never /tmp.
@Suite("Timing writes over a big library", .serialized, .enabled(if: ProcessInfo.processInfo.environment["STARHOP_TIMING"] != nil))
struct LargeLibraryWriteTimingTests {
    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "build/timing", directoryHint: .isDirectory)

    private func songs(_ count: Int, from start: Int = 0) -> [Song] {
        let epoch = Date(timeIntervalSince1970: 1_700_000_000)
        return (start..<(start + count)).map { n in
            Song(
                id: "am:\(1_000_000_000 + n)", title: "Crate Track \(n) (feat. Guest \(n % 97))", artist: "Crate Artist \(n % 640)",
                durationMs: 180_000 + n % 1_000, appleMusicId: String(1_000_000_000 + n), genres: ["Dance"],
                bpm: ResolvedValue(value: 120 + Double(n % 20), source: .previewEstimate, confidence: 0.8, date: epoch),
                key: ResolvedValue(value: MusicalKey(tonic: n % 12, mode: n % 2 == 0 ? .major : .minor), source: .previewEstimate, confidence: 0.7, date: epoch),
                addedAt: epoch.addingTimeInterval(Double(n))
            )
        }
    }

    private func ms(_ duration: Duration) -> String {
        String(format: "%8.2f ms", Double(duration.components.attoseconds) / 1e15 + Double(duration.components.seconds) * 1e3)
    }

    private func fresh(_ name: String) throws -> StarhopDatabase {
        let url = Self.folder.appending(path: name + ".sqlite")
        for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
        return try StarhopDatabase.open(at: url)
    }

    @Test("Adding songs: one into 5,000, and imports of 500 and 5,000")
    func adding() throws {
        let clock = ContinuousClock()
        let database = try fresh("adding")
        var start = clock.now
        try database.editor.addSongs(songs(5_000))
        print("TIMING addSongs, 5,000 into an empty library               \(ms(clock.now - start))")

        for run in 0..<5 {
            let one = songs(1, from: 10_000 + run)
            start = clock.now
            try database.editor.addSongs(one, reviving: true)
            print("TIMING addSongs([one new]) into 5,000 (run \(run))              \(ms(clock.now - start))")
        }
        for run in 0..<3 {
            let have = songs(1, from: 100 + run)
            start = clock.now
            try database.editor.addSongs(have, reviving: true)
            print("TIMING addSongs([one already there]) into 5,000 (run \(run))     \(ms(clock.now - start))")
        }
        start = clock.now
        try database.editor.importFile(songs: songs(500, from: 20_000))
        print("TIMING importFile, 500 new into 5,000                        \(ms(clock.now - start))")
        start = clock.now
        try database.editor.importFile(songs: songs(5_000, from: 30_000))
        print("TIMING importFile, 5,000 new into 5,500                      \(ms(clock.now - start))")
        start = clock.now
        try database.editor.importFile(songs: songs(5_000))
        print("TIMING importFile, 5,000 already there into 10,500           \(ms(clock.now - start))")
    }
}
