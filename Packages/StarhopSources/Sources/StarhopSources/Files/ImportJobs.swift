import Foundation

/// What an import does with the URLs it was given: picked, dropped or opened, one or many, files and folders.
///
/// Every music file among them, and every music folder, is one review (the music files' own). Each other
/// file (a backup, a rekordbox collection, a CSV playlist) is a job of its own, run one after another as each
/// is finished with, so none of them is dropped (the import took the first and ignored the rest). Files it
/// doesn't open are left out, unless that's everything, when the first is the one reported.
public enum ImportJobs {
    public enum Job: Equatable, Sendable {
        /// Music files and folders to look through for music, in one review.
        case music(files: [URL], folders: [URL])
        /// A backup, rekordbox collection or CSV playlist.
        case file(URL, kind: ImportFileKind)
        /// A file the import doesn't open, when nothing else was given.
        case unsupported(URL)
    }

    /// The jobs for `urls`, in the order their first URL came. A folder is a music folder.
    public static func plan(_ urls: [URL], isFolder: (URL) -> Bool = ImportJobs.isFolder) -> [Job] {
        var jobs: [Job] = []
        var music: (files: [URL], folders: [URL])?
        var musicPlace: Int?
        for url in urls {
            if isFolder(url) {
                music = (music?.files ?? [], (music?.folders ?? []) + [url])
                if musicPlace == nil { musicPlace = jobs.count; jobs.append(.music(files: [], folders: [])) }
                continue
            }
            switch ImportFileKind(url) {
            case .audio:
                music = ((music?.files ?? []) + [url], music?.folders ?? [])
                if musicPlace == nil { musicPlace = jobs.count; jobs.append(.music(files: [], folders: [])) }
            case let kind where kind != .unsupported:
                jobs.append(.file(url, kind: kind))
            default:
                continue
            }
        }
        if let musicPlace, let music { jobs[musicPlace] = .music(files: music.files, folders: music.folders) }
        if jobs.isEmpty, let first = urls.first { return [.unsupported(first)] }
        return jobs
    }

    /// Whether `url` is a folder on disk.
    public static func isFolder(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
    }
}
