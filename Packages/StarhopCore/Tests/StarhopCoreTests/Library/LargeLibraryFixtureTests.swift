import Foundation
import Testing
@testable import StarhopCore

/// Writes `LargeLibrary` as backups the app can import (`-StarhopImport`), for timing the app over a big library
/// on the Mac: the Star Map's first draw, and the screen during a big import. Off unless `STARHOP_TIMING=1`:
///
///     STARHOP_TIMING=1 swift test --filter LargeLibraryFixture
///
/// The files go in the checkout's build/timing folder (never /tmp): large-2000.starhop.json and so on.
@Suite("Big library backups for timing the app", .enabled(if: ProcessInfo.processInfo.environment["STARHOP_TIMING"] != nil))
struct LargeLibraryFixtureTests {
    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "build/timing", directoryHint: .isDirectory)

    /// A big crate is mostly unlinked: Nick's import made 271 songs with 31 linked. These link about one song
    /// in six.
    @Test("Backups of 2,000, 5,000 and 10,000 songs", arguments: [(2_000, 300), (5_000, 800), (10_000, 1_500)])
    func write(count: Int, transitions: Int) throws {
        let songs = LargeLibrary.songs(count)
        let links = LargeLibrary.transitions(among: songs.sorted { ($0.title, $0.id) < ($1.title, $1.id) }, count: transitions)
        let backup = StarhopBackup(exportedAt: Date(timeIntervalSince1970: 1_764_000_000), songs: songs, transitions: links)
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        let url = Self.folder.appending(path: "large-\(count).starhop.json")
        try backup.encoded().write(to: url)
        print("FIXTURE \(url.path): \(songs.count) songs, \(links.count) transitions")
    }
}
