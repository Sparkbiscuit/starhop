import Foundation
import GRDB
import StarhopCore

/// StarhopStore: one GRDB `DatabasePool` shared directly (it's thread-safe), migrations from day one,
/// repositories, CKSyncEngine sync and backups (docs/spec/architecture.md, docs/spec/data-model.md).
///
/// Schema v1, the repositories and the backup importer arrive in M0 step 3. Until then this holds the
/// dependency graph together and the one convention the importer needs from the start.
public enum StarhopStore {
    /// The `app` values a backup file may carry: the web prototype wrote `segue` (bundle version 1),
    /// the native app writes `starhop` (version 2). Anything else isn't ours to import.
    public static let bundleAppNames: Set<String> = ["segue", "starhop"]

    /// An empty in-memory database, for tests until the real schema lands.
    public static func makeInMemoryDatabase() throws -> DatabaseQueue {
        try DatabaseQueue()
    }
}
