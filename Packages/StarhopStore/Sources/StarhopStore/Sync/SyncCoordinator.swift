import Foundation
import GRDB
import StarhopCore

/// The parts of `CKSyncEngine` the coordinator drives, so a fake can stand in for it in tests.
/// `CloudSyncEngine` is the real one.
public protocol SyncEngineDriver: AnyObject, Sendable {
    /// The record changes the engine is holding to send.
    var pendingChanges: [SyncPendingChange] { get }
    func add(_ changes: [SyncPendingChange])
    func remove(_ changes: [SyncPendingChange])
    /// Asks the engine to create Starhop's zone before it sends records.
    func addZoneSave()
    func fetchChanges() async throws
    func sendChanges() async throws
    /// Throws away the engine's state and starts again, fetching everything: after the person settles an
    /// account change.
    func restartFromScratch() async
}

/// An iCloud account change, by user record name.
public enum SyncAccountChange: Sendable, Hashable {
    case signIn(currentUser: String)
    case signOut(previousUser: String)
    case switchAccounts(previousUser: String, currentUser: String)
}

/// Why Starhop's zone left iCloud.
public enum SyncZoneDeletion: Sendable, Hashable {
    /// Deleted: the person removed Starhop's data in Settings.
    case deleted
    /// Purged, as when iCloud data is reset.
    case purged
    /// The person reset their encrypted iCloud data; Apple's advice is to upload everything again.
    case encryptedDataReset
}

/// Why a save or delete failed, in the terms the coordinator acts on.
public enum SyncFailure: Error, Sendable, Hashable {
    /// Someone else saved the record first; carries the server's copy when CloudKit sent it.
    case serverRecordChanged(SyncRecord?)
    /// The zone isn't there (never made, or lost).
    case zoneNotFound
    /// The person deleted Starhop's data from iCloud: sync pauses rather than making the zone again.
    case zoneDeletedByPerson
    /// The server doesn't have the record this device thought it had.
    case unknownItem
    /// The person's iCloud storage is full.
    case quotaExceeded
    /// Network, rate limit, a busy zone, a signed-out account: the engine tries again by itself.
    case retryable
    /// Anything else, with CloudKit's error code.
    case other(Int)
}

/// What the engine reports, in plain values (`CKSyncEngine.Event`, translated).
public enum SyncEvent: Sendable {
    case stateUpdate(Data)
    case accountChange(SyncAccountChange)
    case zoneDeleted(SyncZoneDeletion)
    case fetchedRecordChanges(modified: [SyncRecord], deleted: [SyncRecordDeletion])
    case sentRecordChanges(
        saved: [SyncRecord],
        failedSaves: [(recordName: String, failure: SyncFailure)],
        deleted: [String],
        failedDeletes: [(recordName: String, failure: SyncFailure)]
    )
    case didFetchChanges
}

/// Where sync stands, for the app's quiet status row.
public enum SyncStatus: Sendable, Hashable {
    /// Syncing as it should.
    case on
    /// No iCloud account on this device: everything works locally.
    case signedOut
    /// Waiting on the person: an account change or deleted iCloud data (`SyncPause`).
    case paused(SyncPause)
    /// iCloud storage is full; changes wait on this device until there's room.
    case iCloudFull
}

/// The engine's delegate: decides what goes up, applies what comes down, and keeps the bookkeeping in the
/// database (`SyncStore`). Driven by a `SyncEngineDriver`, the real `CKSyncEngine` or a test's fake.
///
/// - **Sending.** Local edits are marked by the database's triggers. `localChangesDidCommit()` hands new
///   ones to the engine (the app calls it when `syncPending` changes; `CloudSyncEngine` observes that).
///   When the engine builds a batch it asks for each record (`recordToSave(named:)`), which carries only
///   the fields that changed since the server's copy. A save that lands clears the change it carried and
///   no later one.
/// - **Receiving.** Fetched records are applied without being marked as local edits, merged where this
///   device has unsent changes (`SyncMerge`), and the results that differ from iCloud's go back up.
/// - **Errors.** A conflict merges with the server's copy and sends again. A missing zone is made again and
///   everything goes up. A record the server lost goes up as new. A full iCloud stops sending until the next
///   launch or `retry()`; the changes wait in the database. Network trouble is the engine's to retry.
/// - **Accounts.** Signing in uploads the library to that account. Signing out keeps the library here and
///   forgets only what this device knew about iCloud. A different account than the library last synced
///   with pauses sync until the person chooses (`keepLocalLibrary()` or `removeLocalLibrary()`).
public actor SyncCoordinator {
    let store: SyncStore
    let context: SyncMergeContext
    private weak var engine: (any SyncEngineDriver)?
    /// The highest pending change already handed to the engine.
    private var handedOver: Int64 = 0
    /// Saves in flight: what each carried, until CloudKit answers.
    private var inFlight: [String: (seq: Int64, fields: SyncFields)] = [:]
    private var iCloudFull = false
    private var signedOut = false

    public init(database: StarhopDatabase, context: SyncMergeContext) {
        self.store = database.sync
        self.context = context
    }

    /// Connects the engine, makes sure the zone will exist, and hands it every pending change. With no
    /// saved state, sync counts as off until the engine reports an account.
    public func attach(_ engine: any SyncEngineDriver) throws {
        self.engine = engine
        if try store.engineState() == nil {
            signedOut = true
            engine.addZoneSave()
        }
        try handOverAll()
    }

    /// Whether the device has a usable iCloud account, as the app or the engine checked it at launch.
    /// The engine reports sign-ins and sign-outs as they happen; this covers a launch with neither.
    public func accountAvailable(_ available: Bool) {
        signedOut = !available
    }

    public var status: SyncStatus {
        get throws {
            if let pause = try store.pause() { return .paused(pause) }
            if signedOut { return .signedOut }
            return iCloudFull ? .iCloudFull : .on
        }
    }

    /// The engine's saved state, for `CKSyncEngine.Configuration`.
    public func savedEngineState() throws -> Data? {
        try store.engineState()
    }

    // MARK: - Local changes

    /// Hands the engine the changes made since the last call. Cheap when there are none.
    public func localChangesDidCommit() throws {
        guard try store.pause() == nil else { return }
        let pending = try store.pending(after: handedOver)
        hand(pending)
    }

    /// Tries again what a full iCloud held back.
    public func retry() throws {
        iCloudFull = false
        try handOverAll()
    }

    /// Hands the engine every pending change in the database. What the engine holds that the database
    /// no longer wants (settled by a merge) is dropped when the engine asks for it (`recordToSave`).
    private func handOverAll() throws {
        guard try store.pause() == nil else { return }
        hand(try store.pending())
    }

    /// A save replaces a pending delete of the same record, and the other way round.
    private func hand(_ pending: [SyncStore.Pending]) {
        guard let engine, !pending.isEmpty else { return }
        engine.remove(pending.map(\.change.opposite))
        engine.add(pending.map(\.change))
        handedOver = max(handedOver, pending.map(\.seq).max() ?? 0)
    }

    // MARK: - Building batches

    /// The record to save for a pending save, with only its changed fields; nil when there's nothing to
    /// send (the engine then drops the change). Remembers what went, until CloudKit answers.
    public func recordToSave(named name: String) throws -> SyncRecord? {
        guard try store.pause() == nil, !iCloudFull else { return nil }
        guard let outgoing = try store.outgoing(recordName: name) else { return nil }
        inFlight[name] = (outgoing.seq, outgoing.fields)
        return outgoing.record
    }

    // MARK: - Events

    public func handle(_ event: SyncEvent) async {
        do {
            switch event {
            case let .stateUpdate(data):
                try store.saveEngineState(data)
            case let .accountChange(change):
                try accountChanged(change)
            case let .zoneDeleted(reason):
                try zoneDeleted(reason)
            case let .fetchedRecordChanges(modified, deleted):
                try fetched(modified, deleted)
            case let .sentRecordChanges(saved, failedSaves, deleted, failedDeletes):
                try sent(saved: saved, failedSaves: failedSaves, deleted: deleted, failedDeletes: failedDeletes)
            case .didFetchChanges:
                try purge()
            }
        } catch {
            lastError = String(describing: error)
            // A database error mid-event: what the engine reported is lost to this device, so start again
            // from iCloud's copy. Merges are settled, so fetching everything again is safe. Once per launch,
            // so an error that keeps happening (a full disk) can't loop; the changes wait in the database.
            guard !restartedAfterError else { return }
            restartedAfterError = true
            try? store.forgetServerState()
            await engine?.restartFromScratch()
        }
    }

    /// The last error an event hit, for the debug row.
    public private(set) var lastError: String?
    private var restartedAfterError = false

    private func accountChanged(_ change: SyncAccountChange) throws {
        switch change {
        case let .signIn(user):
            signedOut = false
            let previous = try store.accountID()
            if previous == nil || previous == user {
                try store.setAccountID(user)
                try store.markEverythingPending()
                engine?.addZoneSave()
                try handOverAll()
            } else {
                try store.forgetServerState()
                try store.setPause(.accountChanged(newAccountID: user))
            }
        case .signOut:
            signedOut = true
            try store.forgetServerState()
        case let .switchAccounts(_, user):
            signedOut = false
            try store.forgetServerState()
            try store.setPause(.accountChanged(newAccountID: user))
        }
    }

    private func zoneDeleted(_ reason: SyncZoneDeletion) throws {
        try store.forgetServerState()
        switch reason {
        case .encryptedDataReset:
            try store.markEverythingPending()
            engine?.addZoneSave()
            try handOverAll()
        case .deleted, .purged:
            try store.setPause(.iCloudDataDeleted)
            if let engine {
                engine.remove(engine.pendingChanges)
            }
        }
    }

    private func fetched(_ modified: [SyncRecord], _ deleted: [SyncRecordDeletion]) throws {
        // While paused, iCloud's records belong to a choice not yet made; a restart fetches them again.
        guard try store.pause() == nil else { return }
        let report = try store.apply(modified, deletions: deleted, context: context)
        engine?.remove(report.cancelledDeletes.map(SyncPendingChange.delete))
        // Merges that differ from iCloud's copy, and the repairs, are new pending changes.
        try localChangesDidCommit()
    }

    private func sent(
        saved: [SyncRecord],
        failedSaves: [(recordName: String, failure: SyncFailure)],
        deleted: [String],
        failedDeletes: [(recordName: String, failure: SyncFailure)]
    ) throws {
        var again: [SyncPendingChange] = []
        if !saved.isEmpty { iCloudFull = false }
        for record in saved {
            let sent = inFlight.removeValue(forKey: record.recordName)
            if try store.didSave(recordName: record.recordName, systemFields: record.systemFields, sent: sent) {
                again.append(.save(record.recordName))
            }
        }

        var zoneMissing = false, zoneDeletedByPerson = false
        for (name, failure) in failedSaves {
            inFlight[name] = nil
            switch failure {
            case let .serverRecordChanged(server?):
                // Merge with the server's copy; send again only if the merge differs from it.
                let report = try store.apply([server], context: context)
                again += report.needsSend.map(SyncPendingChange.save)
            case .serverRecordChanged(nil), .retryable:
                again.append(.save(name))
            case .zoneNotFound:
                zoneMissing = true
            case .zoneDeletedByPerson:
                zoneDeletedByPerson = true
            case .unknownItem:
                try store.forgetServerRecord(recordName: name)
                again.append(.save(name))
            case .quotaExceeded:
                iCloudFull = true
            case .other:
                // Left pending in the database; the next launch tries again.
                break
            }
        }

        for name in deleted {
            try store.didDelete(recordName: name)
        }
        for (name, failure) in failedDeletes {
            switch failure {
            case .unknownItem, .zoneNotFound, .zoneDeletedByPerson:
                try store.didDelete(recordName: name)
            case .retryable, .serverRecordChanged:
                again.append(.delete(name))
            case .quotaExceeded, .other:
                break
            }
        }

        if zoneDeletedByPerson {
            try zoneDeleted(.deleted)
        } else if zoneMissing {
            // The zone is gone, and every record with it: make it again and send everything.
            try store.forgetServerState()
            try store.markEverythingPending()
            engine?.addZoneSave()
            try handOverAll()
        } else if !again.isEmpty, try store.pause() == nil, !iCloudFull {
            engine?.remove(again.map(\.opposite))
            engine?.add(again)
        }
    }

    private func purge() throws {
        guard try store.pause() == nil else { return }
        let cutoff = context.now().addingTimeInterval(-SyncStore.tombstoneWindow)
        if try store.purgeTombstones(before: cutoff) > 0 {
            try localChangesDidCommit()
        }
    }

    // MARK: - The person's choices

    /// After an account change: keep this device's library and merge it into the new account.
    public func keepLocalLibrary() async throws {
        guard case let .paused(.accountChanged(user))? = try? status else { return }
        try store.setAccountID(user)
        try store.setPause(nil)
        try store.forgetServerState()
        try store.markEverythingPending()
        handedOver = 0
        await engine?.restartFromScratch()
        engine?.addZoneSave()
        try handOverAll()
    }

    /// After an account change: remove this device's library (the old account's iCloud copy stays) and
    /// take the new account's.
    public func removeLocalLibrary() async throws {
        guard case let .paused(.accountChanged(user))? = try? status else { return }
        try store.removeLocalLibrary()
        try store.setAccountID(user)
        try store.setPause(nil)
        try store.forgetServerState()
        handedOver = 0
        await engine?.restartFromScratch()
        engine?.addZoneSave()
    }

    /// After Starhop's iCloud data was deleted: upload this device's library again. Starts the engine
    /// afresh too, so whatever another device uploaded while this one was paused is fetched and merged.
    public func uploadLibraryAgain() async throws {
        guard case .paused(.iCloudDataDeleted)? = try? status else { return }
        try store.setPause(nil)
        try store.forgetServerState()
        try store.markEverythingPending()
        handedOver = 0
        await engine?.restartFromScratch()
        engine?.addZoneSave()
        try handOverAll()
    }
}
