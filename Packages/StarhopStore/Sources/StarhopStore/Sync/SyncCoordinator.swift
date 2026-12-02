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
///   everything goes up. A record the server lost goes up as new. A full iCloud stops sending until
///   `retry()` or the next fetch; the changes wait in the database. Network trouble is the engine's to
///   retry. A fetch that fails to apply is fetched again in full (`recover(from:)`).
/// - **Accounts.** Signing in uploads the library to that account. Signing out keeps the library here and
///   forgets only the change tags; the merge bases stay. A different account than the library last synced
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
    /// Set when applying part of the current fetch failed, so its end doesn't count as a clean fetch.
    private var fetchFailed = false
    /// The engine's latest state while a refetch is owed: saved only once a fetch applies cleanly.
    private var heldState: Data?
    /// True while the engine is fetching everything (it started with no state), and no apply has failed
    /// since: only such a fetch settles an owed refetch.
    private var fetchingEverything = false
    private var restartedAfterError = false

    /// The last error an event hit, for the debug row.
    public private(set) var lastError: String?

    /// The sample sky's database (`SampleSkyLibrary`): it never reaches iCloud.
    private let isSampleSky: Bool

    public init(database: StarhopDatabase, context: SyncMergeContext) {
        self.store = database.sync
        self.context = context
        isSampleSky = database.isSampleSky
    }

    /// Points the coordinator at its engine before the engine starts, so events that come at once (an
    /// account sign-in) reach an engine. `attach` follows.
    public func connect(_ engine: any SyncEngineDriver) {
        self.engine = engine
    }

    /// Connects the engine, makes sure the zone will exist, and hands it every pending change.
    /// - Parameter isFresh: whether the engine started with no saved state; read from the database when
    ///   nil. A fresh engine makes the zone, and sync counts as off until an account is confirmed.
    public func attach(_ engine: any SyncEngineDriver, isFresh: Bool? = nil) throws {
        guard !isSampleSky else { throw SampleSkyRefusal.sync }
        self.engine = engine
        if try isFresh ?? (savedEngineState() == nil) {
            signedOut = true
            fetchingEverything = true
            engine.addZoneSave()
        }
        try handOverAll()
    }

    /// Whether the device has a usable iCloud account, as checked at launch. The engine reports sign-ins
    /// and sign-outs as they happen; this covers a launch with neither.
    public func accountAvailable(_ available: Bool) {
        signedOut = !available
    }

    /// The account the device is signed in to, as checked at launch (`CKContainer.userRecordID()`), for
    /// an engine that doesn't report a sign-in itself. A library that never synced is uploaded to it; a
    /// library that last synced with another account pauses for the person's choice.
    public func confirmAccount(_ user: String) throws {
        signedOut = false
        let pause = try store.pause()
        if try store.accountID() == user {
            // The library's own account: nothing to do, unless sync paused for another account the device
            // has since left, which is over.
            guard case .accountChanged? = pause else { return }
        } else {
            guard pause == nil else { return }
        }
        try accountChanged(.signIn(currentUser: user))
    }

    public var status: SyncStatus {
        get throws {
            if let pause = try store.pause() { return .paused(pause) }
            if signedOut { return .signedOut }
            return iCloudFull ? .iCloudFull : .on
        }
    }

    /// The engine's saved state, for `CKSyncEngine.Configuration`: none when a refetch is owed.
    public func savedEngineState() throws -> Data? {
        try store.needsRefetch() ? nil : store.engineState()
    }

    /// How many records have changes iCloud hasn't taken yet, for the debug row.
    public func pendingCount() throws -> Int {
        try store.pendingCount()
    }

    // MARK: - Local changes

    /// Hands the engine the changes made since the last call. Cheap when there are none.
    public func localChangesDidCommit() throws {
        guard try store.pause() == nil else { return }
        let pending = try store.pending(after: handedOver)
        hand(pending)
    }

    /// Hands over again everything still pending: what a full iCloud held back, and anything the engine
    /// dropped. The app calls it when it comes to the front; the coordinator after every fetch.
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
        guard let engine, !pending.isEmpty, !isSampleSky else { return }
        engine.remove(pending.map(\.change.opposite))
        engine.add(pending.map(\.change))
        handedOver = max(handedOver, pending.map(\.seq).max() ?? 0)
    }

    // MARK: - Building batches

    /// The record to save for a pending save, with only its changed fields; nil when there's nothing to
    /// send, and then the engine's driver drops the change (CKSyncEngine keeps it otherwise). Remembers
    /// what went, until CloudKit answers.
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
                if try store.needsRefetch() {
                    heldState = data
                } else {
                    try store.saveEngineState(data)
                }
            case let .accountChange(change):
                try accountChanged(change)
            case let .zoneDeleted(reason):
                try zoneDeleted(reason)
            case let .fetchedRecordChanges(modified, deleted):
                do {
                    try fetched(modified, deleted)
                } catch {
                    fetchFailed = true
                    throw error
                }
            case let .sentRecordChanges(saved, failedSaves, deleted, failedDeletes):
                try sent(saved: saved, failedSaves: failedSaves, deleted: deleted, failedDeletes: failedDeletes)
            case .didFetchChanges:
                try fetchEnded()
            }
        } catch {
            await recover(from: error)
        }
    }

    /// A database error mid-event. If it was a fetch, the engine already counts those changes delivered,
    /// so a refetch is owed: recorded in the database, so a relaunch owes it too, and the engine's state
    /// isn't saved until a fetch applies cleanly. Once per launch the engine starts again at once; an
    /// error that keeps happening (a full disk) can't loop, and the changes wait in the database.
    private func recover(from error: any Error) async {
        lastError = String(describing: error)
        fetchingEverything = false
        try? store.setNeedsRefetch(true)
        try? store.forgetServerState()
        guard !restartedAfterError else { return }
        restartedAfterError = true
        await restart()
    }

    /// A fresh engine: it fetches everything, and every pending change is handed over again.
    private func restart() async {
        handedOver = 0
        heldState = nil
        fetchingEverything = true
        fetchFailed = false
        await engine?.restartFromScratch()
        engine?.addZoneSave()
        try? handOverAll()
    }

    private func accountChanged(_ change: SyncAccountChange) throws {
        switch change {
        case let .signIn(user):
            signedOut = false
            let previous = try store.accountID()
            if previous == nil || previous == user {
                // Back on the library's own account: a pause for another account it moved to is over. The
                // merge bases stayed (`forgetServerState` keeps them), so what goes up merges as it should.
                if case .accountChanged? = try store.pause() {
                    try store.setPause(nil)
                }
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
            if try store.accountID() == user {
                // Back to the account the library syncs with, from another one: as signing in to it again.
                try accountChanged(.signIn(currentUser: user))
            } else {
                try store.setPause(.accountChanged(newAccountID: user))
            }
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

    /// The end of a fetch: a clean one settles an owed refetch; then the purge, and a retry: everything pending
    /// is handed over again, what a full iCloud held back included, so nothing waits for a relaunch.
    private func fetchEnded() throws {
        if fetchingEverything, !fetchFailed, try store.needsRefetch() {
            try store.setNeedsRefetch(false)
            if let heldState {
                try store.saveEngineState(heldState)
                self.heldState = nil
            }
        }
        if !fetchFailed { fetchingEverything = false }
        fetchFailed = false
        guard try store.pause() == nil else { return }
        let cutoff = context.now().addingTimeInterval(-SyncStore.tombstoneWindow)
        try store.purgeTombstones(before: cutoff)
        try retry()
    }

    private func sent(
        saved: [SyncRecord],
        failedSaves: [(recordName: String, failure: SyncFailure)],
        deleted: [String],
        failedDeletes: [(recordName: String, failure: SyncFailure)]
    ) throws {
        var again: [SyncPendingChange] = []
        if !saved.isEmpty { iCloudFull = false }
        // In one transaction, so the engine's and the status row's observers fire once per send, not per record.
        var landed: [SyncStore.Saved] = []
        for record in saved {
            landed.append((record.recordName, record.systemFields, inFlight.removeValue(forKey: record.recordName)))
        }
        again += try store.didSave(landed).map(SyncPendingChange.save)

        var zoneMissing = false, zoneDeletedByPerson = false
        var conflicts: [SyncRecord] = []
        for (name, failure) in failedSaves {
            inFlight[name] = nil
            switch failure {
            case let .serverRecordChanged(server?):
                conflicts.append(server)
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
            case let .other(code):
                // Left pending in the database; handed over again after the next fetch.
                lastError = "CloudKit error \(code) saving \(name)"
            }
        }
        if !conflicts.isEmpty {
            // Merged with the server's copies in one go; sent again only where the merge differs.
            let report = try store.apply(conflicts, context: context)
            again += report.needsSend.map(SyncPendingChange.save)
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
            case .quotaExceeded:
                break
            case let .other(code):
                lastError = "CloudKit error \(code) deleting \(name)"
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

    // MARK: - The person's choices

    /// After an account change: keep this device's library and merge it into the new account. The new
    /// account's records share no history with this library, so the merge bases go too.
    public func keepLocalLibrary() async throws {
        guard case let .paused(.accountChanged(user))? = try? status else { return }
        try store.setAccountID(user)
        try store.setPause(nil)
        try store.forgetServerState(keepingBases: false)
        try store.markEverythingPending()
        await restart()
    }

    /// After an account change: remove this device's library (the old account's iCloud copy stays) and
    /// take the new account's.
    public func removeLocalLibrary() async throws {
        guard case let .paused(.accountChanged(user))? = try? status else { return }
        try store.removeLocalLibrary()
        try store.setAccountID(user)
        try store.setPause(nil)
        try store.forgetServerState(keepingBases: false)
        await restart()
    }

    /// After Starhop's iCloud data was deleted: upload this device's library again. Starts the engine
    /// afresh too, so whatever another device uploaded while this one was paused is fetched and merged.
    public func uploadLibraryAgain() async throws {
        guard case .paused(.iCloudDataDeleted)? = try? status else { return }
        try store.setPause(nil)
        try store.forgetServerState()
        try store.markEverythingPending()
        await restart()
    }
}
