import Foundation
import GRDB
import StarhopCore

/// Why a file the user opened didn't import, in the three ways the app words it (docs/design/m0-screens.md,
/// States: "Not a backup", "Newer version", "Unreadable"). Values only: the app writes the words.
public enum BackupOpeningFailure: Error, Sendable, Hashable {
    /// Not JSON, or JSON without a known `app` key, or an older version nothing reads.
    case notBackup
    /// A known app with a version above the one this build reads: the file came from a newer Starhop.
    case newerVersion
    /// The file couldn't be read, its records were malformed, or the database refused the import.
    case unreadable

    public init(_ error: BackupFileError) {
        switch error {
        case .notJSONObject, .missingApp, .unknownApp:
            self = .notBackup
        case let .unsupportedVersion(app, version):
            if let version, version > app.version {
                self = .newerVersion
            } else {
                self = .notBackup
            }
        case .malformed:
            self = .unreadable
        }
    }
}

/// What opening a backup did, for the import sheet: the merge counts, what the file held, and the facts
/// the sheet's footnotes show. Values only.
public struct BackupOpeningReport: Sendable, Hashable {
    /// The file's own name, which also decided the source of a web bundle's analysis values.
    public var fileName: String
    public var summary: ImportSummary
    /// How many of the file's live songs now have both a BPM and a key in the library.
    public var songsWithBPMAndKey: Int
    /// Where the map starts after the import: the start of the longest chain in the whole library
    /// (`TransitionGraph.chainStart(among:)`, songs in the order they were added). Nil for an empty library.
    public var chainStartID: String?

    public init(fileName: String, summary: ImportSummary, songsWithBPMAndKey: Int, chainStartID: String?) {
        self.fileName = fileName
        self.summary = summary
        self.songsWithBPMAndKey = songsWithBPMAndKey
        self.chainStartID = chainStartID
    }

    /// Songs in the file that were already in the library, changed by it or not.
    public var songsAlreadyHere: Int {
        summary.songs.updated + summary.songs.unchanged
    }

    /// True when the file added and changed nothing: the "Already in your library" sheet.
    public var isNothingNew: Bool {
        let counts = [summary.songs, summary.transitions, summary.setlists, summary.ideas]
        return counts.allSatisfy { $0.added == 0 && $0.updated == 0 } && summary.rekeyedSongs == 0
    }
}

extension BackupImporter {
    /// Opens a backup the user picked, dropped or opened from another app: checks its `app` key, imports it
    /// in one transaction, and reports what happened. The caller reads the bytes (inside security-scoped
    /// access) and passes the file's real name, which decides whether a web bundle's analysis values are
    /// preview estimates (`WebBundle.analysisSource(forFileName:)`). Synchronous and thread-safe: the app
    /// calls it off the main actor.
    public func open(_ data: Data, fileName: String, at date: Date = Date()) throws(BackupOpeningFailure) -> BackupOpeningReport {
        let file: BackupFile
        do {
            file = try BackupFile.read(data)
        } catch {
            throw BackupOpeningFailure(error)
        }
        let snapshot = file.snapshot(analysisSource: WebBundle.analysisSource(forFileName: fileName))
        do {
            return try writer.write { db in
                let summary = try Self.merge(snapshot, into: db, at: date)
                let aliases = try SongAliasRepository.map(db)
                let fileSongIDs = Set(snapshot.songs.filter { !$0.isDeleted }.map { aliases.resolve($0.id) })
                let songs = try SongRepository.live.order(Column("addedAt"), StoreColumn.id).fetchAll(db).map(\.song)
                let complete = songs.filter { fileSongIDs.contains($0.id) && $0.effectiveBPM != nil && $0.effectiveKey != nil }
                let graph = TransitionGraph(try TransitionRepository.all(db))
                return BackupOpeningReport(
                    fileName: fileName,
                    summary: summary,
                    songsWithBPMAndKey: complete.count,
                    chainStartID: graph.chainStart(among: songs.map(\.id))
                )
            }
        } catch {
            throw .unreadable
        }
    }
}
