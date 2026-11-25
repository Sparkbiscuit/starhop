import Foundation

/// The temporary folders a share, a drag or an export writes its file into, and clearing the ones left behind.
///
/// Each export gets a folder of its own (two with one name never collide) inside one parent folder of the
/// temporary directory, so a sweep never touches anything else there. The system copies the file out of its
/// folder, and nothing says when it's done, so a backup (the whole library as JSON) stayed in the temporary
/// directory for every share (audit, 2026-11-18). A folder's name carries the second it was made, so the
/// sweep reads a folder's age from its name: it needs no file timestamp, which the privacy manifest would
/// have to declare, and a folder that isn't one of these is left alone.
public enum ExportScratch {
    /// The parent folder's name inside the temporary directory.
    public static let parentName = "StarhopExports"
    /// How long a folder is kept: a share in progress is minutes old; a day is far past it.
    public static let lifetime: TimeInterval = 86_400

    /// A folder name for an export made at `date`: whole seconds since 1970, a dash, a UUID.
    public static func folderName(at date: Date, id: UUID = UUID()) -> String {
        "\(Int64(date.timeIntervalSince1970))-\(id.uuidString)"
    }

    /// When a folder with this name was made; nil for a name `folderName` didn't write.
    public static func madeAt(folderNamed name: String) -> Date? {
        guard let dash = name.firstIndex(of: "-"), let seconds = Int64(name[..<dash]), seconds >= 0,
              UUID(uuidString: String(name[name.index(after: dash)...])) != nil else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(seconds))
    }

    /// Deletes every export folder in `parent` made more than `maxAge` ago, and returns how many. A folder
    /// with another name, a plain file, and a folder that says it was made in the future (a clock set back)
    /// stay. Failures are skipped: it's housekeeping.
    @discardableResult
    public static func sweep(
        in parent: URL, olderThan maxAge: TimeInterval = lifetime, now: Date = Date(), fileManager: FileManager = .default
    ) -> Int {
        let names = (try? fileManager.contentsOfDirectory(atPath: parent.path)) ?? []
        var removed = 0
        for name in names {
            guard let made = madeAt(folderNamed: name), now.timeIntervalSince(made) > maxAge else { continue }
            let folder = parent.appending(path: name, directoryHint: .isDirectory)
            var isFolder: ObjCBool = false
            guard fileManager.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else { continue }
            if (try? fileManager.removeItem(at: folder)) != nil { removed += 1 }
        }
        return removed
    }
}
