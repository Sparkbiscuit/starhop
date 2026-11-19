import Foundation
import OSLog
import StarhopCore
import StarhopStore

/// The one-time cleanup after the 2026-11-18 iCloud sync soak (`SoakCleanup`, StarhopStore), run as the
/// library opens: after its migrations, before anything reads it (`LibraryModel.openDefault`). Once per
/// library, on every device; a library that never had the soak's records only gets its sync bookkeeping
/// reset. The backup it writes first goes in the app's Documents folder, which Files shows on iPhone and
/// iPad (On My iPhone > Starhop), as `Starhop Library before cleanup <day>.starhop.json`.
///
/// No screen and no words in the app: one line in the unified log (subsystem com.christoforakis.starhop,
/// category cleanup) says what it did. A failure leaves the library as it was and the next launch tries
/// again; the library opens either way.
enum SoakCleanupLaunch {
    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "cleanup")

    nonisolated static func run(on database: StarhopDatabase, at date: Date = Date()) {
        #if DEBUG
        // A scratch library holds the soak's records on purpose: the soak's own runs (App/Debug/SoakDriver.swift).
        if LibraryModel.opensScratchLibrary { return }
        #endif
        do {
            let documents = try FileManager.default.url(
                for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true
            )
            let name = ExportFileName.backup(stem: String(localized: .backupBeforeCleanupStem), on: date)
            switch try SoakCleanup.run(on: database, backupFolder: documents, backupName: name, at: date) {
            case .alreadyDone:
                break
            case .nothingToRemove:
                log.notice("Soak cleanup: nothing of the soak's in this library; sync bookkeeping reset")
            case let .cleaned(counts, backup):
                log.notice("""
                    Soak cleanup: removed \(counts.records, privacy: .public) records (\(counts.summary, privacy: .public)); \
                    backup \(backup.lastPathComponent, privacy: .public); sync bookkeeping reset
                    """)
            case let .backupFailed(reason):
                log.error("Soak cleanup: the backup couldn't be written, so nothing changed; next launch tries again (\(reason, privacy: .public))")
            }
        } catch {
            log.error("Soak cleanup didn't finish, so nothing changed; next launch tries again (\(String(describing: error), privacy: .public))")
        }
    }
}
