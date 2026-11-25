import Foundation

/// Writing a file so a reader never meets it half written: the widget reads the Try Next art the app writes
/// into the App Group at the same time, and a file that exists is taken for a whole one.
public enum AtomicFileWrite {
    /// The start of a temporary file's name, for a folder's housekeeping to recognise a leftover by.
    public static let temporaryPrefix = "tmp-"

    public static func isTemporary(_ fileName: String) -> Bool {
        fileName.hasPrefix(temporaryPrefix)
    }

    /// Has `write` make the file at a temporary name beside `url`, then puts it at `url` in one step,
    /// replacing what was there. If `write` throws, or makes no file, the temporary one is removed, what was
    /// at `url` stays as it was, and the error is thrown.
    public static func replace(_ url: URL, using write: (URL) throws -> Void) throws {
        let fileManager = FileManager.default
        let temporary = url.deletingLastPathComponent()
            .appending(path: temporaryPrefix + UUID().uuidString + "-" + url.lastPathComponent, directoryHint: .notDirectory)
        do {
            try write(temporary)
            guard fileManager.fileExists(atPath: temporary.path) else { throw CocoaError(.fileNoSuchFile) }
            if fileManager.fileExists(atPath: url.path) {
                _ = try fileManager.replaceItemAt(url, withItemAt: temporary)
            } else {
                try fileManager.moveItem(at: temporary, to: url)
            }
        } catch {
            try? fileManager.removeItem(at: temporary)
            throw error
        }
    }
}
