import Foundation
import StarhopSources
import StarhopStore

/// Why Import from djay didn't finish, in the three ways the sheet words it. (Declared on every platform so
/// the import sheet's states stay one type; only the Mac imports from djay.)
enum DjayImportFailure: Error, Equatable, Sendable {
    /// No djay library in the Music folder.
    case notFound
    /// A djay library format this build doesn't read (a newer djay, most likely).
    case unrecognized
    /// The library couldn't be copied, opened or imported.
    case unreadable

    init(_ error: DjayLibraryError) {
        switch error {
        case .notFound: self = .notFound
        case .unrecognized, .undecodable: self = .unrecognized
        case .unreadable: self = .unreadable
        }
    }
}

#if os(macOS)
/// Import from djay (Mac; docs/spec/sources.md, "djay library (Mac), the v1 headline"): find djay's library
/// in the Music folder (the sandbox's `assets.music.read-only` entitlement lets the app read it without a
/// picker), copy its database (with its `-wal` and `-shm`) into the app's own temporary folder, read the copy
/// read-only, delete the copy, and merge its
/// songs into the library through `SourceImporter`. djay's live files are never opened or written.
///
/// Songs only: djay's history becomes suggested transitions, which wait for the review screen, since they're
/// never saved on their own.
enum DjayImport {
    /// Where the copies go: a folder of the app's own in its container's temporary folder. Each import copies
    /// into a new folder inside it and removes that when it's done (`DjayLibraryReader.readCopy`), so two
    /// windows importing at once don't meet.
    static var workFolder: URL {
        FileManager.default.temporaryDirectory.appending(path: "djay-import", directoryHint: .isDirectory)
    }

    /// A copy older than this was left by an import that never finished (the app quit mid-read).
    static let staleAge: TimeInterval = 600

    /// Runs the whole import off the main actor.
    @concurrent
    static func run(into database: StarhopDatabase, at date: Date = Date()) async -> Result<SourceImportReport, DjayImportFailure> {
        guard let libraryFolder = DjayLibrarySnapshot.defaultLibraryFolder() else { return .failure(.notFound) }
        let work = workFolder
        removeStaleCopies(in: work, before: date.addingTimeInterval(-staleAge))
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        } catch {
            return .failure(.unreadable)
        }

        let library: DjayLibrary
        do {
            library = try DjayLibraryReader().readCopy(ofLibraryAt: libraryFolder, workingIn: work)
        } catch {
            return .failure(DjayImportFailure(error))
        }
        do {
            return .success(try database.sourceImporter.importSongs(library.songsForImport(at: date), at: date))
        } catch {
            return .failure(.unreadable)
        }
    }

    private static func removeStaleCopies(in folder: URL, before cutoff: Date) {
        let fileManager = FileManager.default
        let copies = (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for copy in copies {
            let modified = (try? copy.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if let modified, modified < cutoff {
                try? fileManager.removeItem(at: copy)
            }
        }
    }
}
#endif
