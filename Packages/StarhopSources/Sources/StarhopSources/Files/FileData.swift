import Foundation
import StarhopCore

/// A file the person picked, dropped or opened, read whole: a backup, a rekordbox collection, a CSV playlist.
/// Its security scope is held for the read, and the read is coordinated, so a file in iCloud Drive downloads
/// first.
///
/// A file in iCloud Drive that won't download, or one on a drive that stopped answering, never comes back, and
/// the import sat on "Reading the file…" with nothing to press. So the read has a time limit, and it blocks on
/// a thread of its own, never one of the cooperative pool's: one that never comes back is left there, its
/// bytes thrown away, and the caller hears nil on time.
public enum FileData {
    /// The file's bytes, or nil when it can't be read or takes more than `limit`.
    public static func read(_ url: URL, within limit: Duration) async -> Data? {
        let read = await TimeLimit.run(limit) {
            await withCheckedContinuation { (continuation: CheckedContinuation<Data?, Never>) in
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(returning: readBlocking(url))
                }
            }
        }
        return read ?? nil
    }

    /// The file's bytes, read in its security scope. Blocks.
    static func readBlocking(_ url: URL) -> Data? {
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
