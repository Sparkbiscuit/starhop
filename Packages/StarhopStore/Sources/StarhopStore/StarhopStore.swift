import Foundation
import GRDB
import StarhopCore

/// StarhopStore: one GRDB `DatabasePool` shared directly (it's thread-safe), migrations from day one,
/// repositories, backups (.starhop.json), and later CKSyncEngine sync (docs/spec/architecture.md,
/// docs/spec/data-model.md).
///
/// Start with `StarhopDatabase`: `open(at:)` in the app, `inMemory()` in tests and previews.
public enum StarhopStore {
    /// The `app` values a backup file may carry: the web prototype wrote `segue` (bundle version 1),
    /// the native app writes `starhop` (version 2). Anything else isn't ours to import.
    public static let bundleAppNames: Set<String> = Set(BackupApp.allCases.map(\.rawValue))
}
