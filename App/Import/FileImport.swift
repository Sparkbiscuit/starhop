import Foundation
import StarhopCore
import StarhopSources
import UniformTypeIdentifiers

/// What a file is, to the import: a Starhop backup, a rekordbox collection, a CSV playlist, a music file, or
/// something it doesn't open (docs/spec/sources.md). Decided by the file's name and type, before reading it.
enum ImportFileKind: Equatable, Sendable {
    case backup
    case rekordbox
    case csv
    case audio
    case unsupported

    init(_ url: URL) {
        let ext = url.pathExtension.lowercased()
        let type = UTType(filenameExtension: ext)
        if ext == "json" || type?.conforms(to: .json) == true {
            self = .backup
        } else if ext == "xml" || type?.conforms(to: .xml) == true {
            self = .rekordbox
        } else if ["csv", "tsv"].contains(ext) || type?.conforms(to: .commaSeparatedText) == true
            || type?.conforms(to: .tabSeparatedText) == true {
            self = .csv
        } else if AudioFileReader.isAudio(url) {
            self = .audio
        } else {
            self = .unsupported
        }
    }

    /// What the file picker, a drop and Open In accept.
    static let contentTypes: [UTType] = [.json, .xml, .commaSeparatedText, .tabSeparatedText, .audio]
}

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
    @concurrent
    static func read(_ urls: [URL], kind: ImportFileKind, at date: Date = Date()) async -> Result<FileImportRead, FileImportFailure> {
        switch kind {
        case .rekordbox:
            guard let url = urls.first, let data = readData(url) else { return .failure(.unreadable) }
            do {
                let batch = try RekordboxXMLReader().read(data).batch(at: date)
                return batch.tracks.isEmpty ? .failure(.noSongs) : .success(FileImportRead(batch: batch))
            } catch {
                return .failure(.notRekordbox)
            }
        case .csv:
            guard let url = urls.first, let data = readData(url) else { return .failure(.unreadable) }
            do {
                let batch = try PlaylistCSV.read(data, name: url.deletingPathExtension().lastPathComponent, at: date)
                return .success(FileImportRead(batch: batch))
            } catch .noTitleColumn {
                return .failure(.noTitleColumn)
            } catch {
                return .failure(.noSongs)
            }
        case .audio:
            // Held from here: the ones whose tracks come in go on to the review, the rest are let go below.
            let scoped = urls.map(ScopedFile.init)
            do {
                let batch = try await AudioFileReader().read(urls, at: date)
                // `AudioFileReader` names each track "f<index>" by its place in `urls`.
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

    /// The file's bytes, read in its security scope.
    private static func readData(_ url: URL) -> Data? {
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
