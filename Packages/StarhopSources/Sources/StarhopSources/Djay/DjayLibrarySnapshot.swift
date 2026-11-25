import Foundation

// djay's library is on the Mac only, and this reads file dates (`stamps`) to see whether djay wrote while it
// copied, which the privacy manifest would have to declare for iOS: so none of it compiles into the iOS app
// (code audit, 2026-11-24). `DjayLibraryError` and the reader stay on every platform, as the import sheet's
// states are one type.
#if os(macOS)

/// A copy of djay's library database in a folder of Starhop's own, so the importer never opens djay's live
/// file (docs/spec/sources.md: "Never open the live file: copy `MediaLibrary.db`, `-wal` and `-shm` to a
/// temp folder and open the copy read-only"). Nothing under djay's folder is ever written.
///
/// The copy is local only and short-lived: read it, then `remove()` it (docs/spec/data-model.md, local-only
/// data: "the djay database snapshot").
public struct DjayLibrarySnapshot: Sendable, Hashable {
    /// The folder holding the copy.
    public let folder: URL

    /// The copied database.
    public var databaseURL: URL {
        folder.appending(path: Self.databaseName, directoryHint: .notDirectory)
    }

    /// djay's database file inside its library package.
    public static let databaseName = "MediaLibrary.db"
    /// The WAL and its index, copied beside the database when they're there.
    public static let companionSuffixes = ["-wal", "-shm"]
    /// djay's library package, relative to the user's Music folder.
    public static let libraryPathInMusic = "djay/djay Media Library.djayMediaLibrary"
    /// How many times a copy is tried while djay keeps writing.
    static let attempts = 3

    /// djay's library package inside the Music folder `music`.
    public static func libraryFolder(inMusicFolder music: URL) -> URL {
        music.appending(path: libraryPathInMusic, directoryHint: .isDirectory)
    }

    /// Copies the database in `libraryFolder` (with its `-wal` and `-shm`) into a new folder inside
    /// `parent`. djay may be running and writing, so the files' sizes and dates are compared before and after
    /// the copy; a copy that raced a write, or failed because djay removed its WAL as it closed, is thrown
    /// away and made again, up to three times.
    /// - Throws: `.notFound` when there's no database there, `.unreadable` when it can't be copied.
    public static func copy(
        libraryFolder: URL,
        into parent: URL,
        fileManager: FileManager = .default
    ) throws(DjayLibraryError) -> DjayLibrarySnapshot {
        let source = libraryFolder.appending(path: databaseName, directoryHint: .notDirectory)
        guard fileManager.fileExists(atPath: source.path) else { throw .notFound }
        let names = [databaseName] + companionSuffixes.map { databaseName + $0 }

        for _ in 0..<attempts {
            let snapshot = DjayLibrarySnapshot(
                folder: parent.appending(path: "djay-\(UUID().uuidString.lowercased())", directoryHint: .isDirectory)
            )
            do {
                try fileManager.createDirectory(at: snapshot.folder, withIntermediateDirectories: true)
                let before = stamps(of: names, in: libraryFolder, fileManager: fileManager)
                for name in names {
                    let from = libraryFolder.appending(path: name, directoryHint: .notDirectory)
                    // The WAL and its index are there only while djay has the library open, or after.
                    guard name == databaseName || fileManager.fileExists(atPath: from.path) else { continue }
                    try fileManager.copyItem(at: from, to: snapshot.folder.appending(path: name, directoryHint: .notDirectory))
                }
                if stamps(of: names, in: libraryFolder, fileManager: fileManager) == before {
                    return snapshot
                }
            } catch {
                // Tried again below: a file can vanish between the check and the copy.
            }
            snapshot.remove(fileManager: fileManager)
        }
        guard fileManager.fileExists(atPath: source.path) else { throw .notFound }
        throw .unreadable
    }

    /// Deletes the copy. Safe to call twice.
    public func remove(fileManager: FileManager = .default) {
        try? fileManager.removeItem(at: folder)
    }

    private struct Stamp: Hashable {
        var size: Int?
        var modified: Date?
    }

    private static func stamps(of names: [String], in folder: URL, fileManager: FileManager) -> [Stamp] {
        names.map { name in
            let path = folder.appending(path: name, directoryHint: .notDirectory).path
            let attributes = try? fileManager.attributesOfItem(atPath: path)
            return Stamp(
                size: (attributes?[.size] as? NSNumber)?.intValue,
                modified: attributes?[.modificationDate] as? Date
            )
        }
    }
}

extension DjayLibraryReader {
    /// Copies the library in `libraryFolder` into a new folder inside `parent`, reads the copy read-only, and
    /// removes the copy, whatever happens. Synchronous: call it off the main actor.
    public func readCopy(ofLibraryAt libraryFolder: URL, workingIn parent: URL) throws(DjayLibraryError) -> DjayLibrary {
        let snapshot = try DjayLibrarySnapshot.copy(libraryFolder: libraryFolder, into: parent)
        defer { snapshot.remove() }
        return try read(databaseAt: snapshot.databaseURL)
    }
}

extension DjayLibrarySnapshot {
    /// Where djay keeps its library on this Mac: `~/Music/djay/djay Media Library.djayMediaLibrary`, or nil
    /// when there's none.
    ///
    /// Inside the App Sandbox the Music folder `FileManager` gives is the container's, a link to the real one
    /// that `com.apple.security.assets.music.read-only` lets the app read; the user's real home is tried too.
    public static func defaultLibraryFolder(fileManager: FileManager = .default) -> URL? {
        var musicFolders = fileManager.urls(for: .musicDirectory, in: .userDomainMask)
        if let home = realHomeDirectory() {
            musicFolders.append(home.appending(path: "Music", directoryHint: .isDirectory))
        }
        return musicFolders
            .map { libraryFolder(inMusicFolder: $0) }
            .first { fileManager.fileExists(atPath: $0.appending(path: databaseName, directoryHint: .notDirectory).path) }
    }

    /// The user's home folder from the user database, outside any sandbox container.
    private static func realHomeDirectory() -> URL? {
        guard let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir else { return nil }
        return URL(fileURLWithPath: String(cString: directory), isDirectory: true)
    }
}
#endif
