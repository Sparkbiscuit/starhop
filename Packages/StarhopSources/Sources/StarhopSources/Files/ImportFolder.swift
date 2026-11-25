import Foundation

/// The music inside a folder the user gave the import: every music file in it and the folders under it, in
/// path order, so a whole library folder is one review. Hidden files and packages (a `.photoslibrary`, a djay
/// library) are left alone, and so is anything beyond `fileLimit`, which the review counts as skipped.
public enum ImportFolder {
    /// The most music files taken from folders in one import. Each is read for its tags and then, after
    /// Import, read whole; a folder of tens of thousands is better done in parts.
    public static let fileLimit = 2_000

    public struct Found: Equatable, Sendable {
        public var files: [URL]
        /// Music files past the limit.
        public var leftOut: Int
    }

    /// The music in each of `folders`, in order, with what one whole import may take: `limit` files in all,
    /// `taken` of them spoken for already (files picked on their own). Each folder gets only what's left of
    /// the limit after the ones before it, and what it has past that is its `leftOut`.
    public static func musicFiles(
        inEach folders: [URL], taken: Int = 0, limit: Int = fileLimit, fileManager: FileManager = .default
    ) -> [(folder: URL, found: Found)] {
        var room = max(0, limit - taken)
        return folders.map { folder in
            let found = musicFiles(in: folder, limit: room, fileManager: fileManager)
            room -= found.files.count
            return (folder, found)
        }
    }

    /// The music files in `folder`, at most `limit`. Checks for cancellation as it goes.
    public static func musicFiles(
        in folder: URL, limit: Int = fileLimit, fileManager: FileManager = .default
    ) -> Found {
        guard let walk = fileManager.enumerator(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return Found(files: [], leftOut: 0) }
        var files: [URL] = []
        for case let url as URL in walk {
            if Task.isCancelled { break }
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true,
                  AudioFileReader.isAudio(url) else { continue }
            files.append(url)
        }
        // The walk's order is the disk's; the first `limit` by path are the ones kept.
        files.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        return Found(files: Array(files.prefix(limit)), leftOut: max(0, files.count - limit))
    }
}
