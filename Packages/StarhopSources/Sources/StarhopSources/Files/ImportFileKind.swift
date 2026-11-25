import Foundation
import UniformTypeIdentifiers

/// What a file is, to the import: a Starhop backup, a rekordbox collection, a CSV playlist, a music file, or
/// something it doesn't open (docs/spec/sources.md). Decided by the file's name and type, before reading it.
public enum ImportFileKind: Equatable, Sendable {
    case backup
    case rekordbox
    case csv
    case audio
    case unsupported

    public init(_ url: URL) {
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

    /// What the file picker, a drop and Open In accept: the files above, and folders of music.
    public static let contentTypes: [UTType] = [.json, .xml, .commaSeparatedText, .tabSeparatedText, .audio, .folder]
}
