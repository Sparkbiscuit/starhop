import Foundation
import StarhopCore
import StarhopSources

/// Why a rekordbox collection, CSV playlist or music files didn't open, as the import sheet words it.
enum FileImportFailure: Error, Equatable, Sendable {
    /// An XML file that isn't a rekordbox collection, or broken XML.
    case notRekordbox
    /// A CSV with no column of titles.
    case noTitleColumn
    /// A file with nothing in it to import.
    case noSongs
    /// None of the music files would open.
    case noAudio
    /// A kind of file Starhop doesn't open.
    case unsupported
    /// The file couldn't be read at all.
    case unreadable
}

/// What a rekordbox collection, CSV playlist or music files read as: the batch, and for music files each
/// track's file with its security scope still held, so the whole file can be read once it's imported
/// (`FullTrackQueue`). Letting go of `files` lets the scopes go.
struct FileImportRead: Sendable {
    var batch: ImportBatch
    /// Music files only: each track's file, by track ID.
    var files: [String: ScopedFile] = [:]
}

/// Reads rekordbox collections, CSV playlists and music files into an `ImportBatch`, off the main actor,
/// inside each file's security scope (coordinated, so a file in iCloud Drive downloads first). Music files'
/// audio is never copied or kept: only their tags, length and a fingerprint are read here (docs/spec/legal.md),
/// and their scopes stay held for the whole-file reading after Import.
enum FileImportReader {
    /// The longest a collection or playlist file may take to read. A file in iCloud Drive that won't download,
    /// or a drive that stopped answering, held the import in "Reading the file…" for good.
    static let readTimeLimit: Duration = .seconds(60)

    /// `folders` are looked through for music (`ImportFolder`) and add to a music import's files.
    /// `progress` hears how many music files are read, of how many, as each is.
    @concurrent
    static func read(
        _ urls: [URL], folders: [URL] = [], kind: ImportFileKind, at date: Date = Date(),
        progress: (@Sendable (_ done: Int, _ total: Int) -> Void)? = nil
    ) async -> Result<FileImportRead, FileImportFailure> {
        switch kind {
        case .rekordbox:
            guard let url = urls.first, let data = await readData(url) else { return .failure(.unreadable) }
            do {
                let batch = try RekordboxXMLReader().read(data).batch(at: date)
                return batch.tracks.isEmpty ? .failure(.noSongs) : .success(FileImportRead(batch: batch))
            } catch {
                return .failure(.notRekordbox)
            }
        case .csv:
            guard let url = urls.first, let data = await readData(url) else { return .failure(.unreadable) }
            do {
                let batch = try PlaylistCSV.read(data, name: url.deletingPathExtension().lastPathComponent, at: date)
                return .success(FileImportRead(batch: batch))
            } catch .noTitleColumn {
                return .failure(.noTitleColumn)
            } catch {
                return .failure(.noSongs)
            }
        case .audio:
            // Held from here: the ones whose tracks come in go on to the review, the rest are let go below. A
            // folder's scope is held first, since it covers the files inside, and each of them holds it.
            var scoped = urls.map(ScopedFile.init)
            var leftOut = 0
            // The limit is for the whole import, the files picked on their own included: each folder gets
            // what the ones before it left.
            let folderScopes = folders.map(ScopedFile.init)
            let looked = ImportFolder.musicFiles(inEach: folderScopes.map(\.url), taken: scoped.count)
            for (folder, entry) in zip(folderScopes, looked) {
                leftOut += entry.found.leftOut
                scoped += entry.found.files.map { ScopedFile($0, inside: folder) }
            }
            do {
                var batch = try await AudioFileReader().read(scoped.map(\.url), at: date, progress: progress)
                // Music past the folders' limit isn't read, and the review says so as skipped.
                batch.skipped += leftOut
                // `AudioFileReader` names each track "f<index>" by its place in `scoped`.
                let ids = Set(batch.tracks.map(\.id))
                var files: [String: ScopedFile] = [:]
                for (index, file) in scoped.enumerated() where ids.contains("f\(index)") {
                    files["f\(index)"] = file
                }
                return .success(FileImportRead(batch: batch, files: files))
            } catch {
                return .failure(.noAudio)
            }
        case .backup, .unsupported:
            return .failure(.unsupported)
        }
    }

    /// The file's bytes, or nil when it can't be read or takes more than `readTimeLimit`. The coordinated read
    /// blocks, so it runs on a thread of its own, not one of the cooperative pool's.
    private static func readData(_ url: URL) async -> Data? {
        let read = await TimeLimit.run(readTimeLimit) {
            await withCheckedContinuation { (continuation: CheckedContinuation<Data?, Never>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(returning: readDataBlocking(url))
                }
            }
        }
        return read ?? nil
    }

    /// The file's bytes, read in its security scope.
    private static func readDataBlocking(_ url: URL) -> Data? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        var data: Data?
        var coordinationError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinationError) { readURL in
            data = try? Data(contentsOf: readURL)
        }
        return data ?? (try? Data(contentsOf: url))
    }
}
