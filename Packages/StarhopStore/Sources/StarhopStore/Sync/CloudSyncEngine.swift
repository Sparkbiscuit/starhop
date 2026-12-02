import CloudKit
import Foundation
import GRDB
import Synchronization

/// The real sync engine: `CKSyncEngine` on Starhop's zone in the person's private iCloud database
/// (docs/spec/architecture.md, Persistence and iCloud sync), with `SyncCoordinator` making every decision.
///
/// This type only translates: CloudKit's events and errors into `SyncEvent`s, `SyncRecord`s into
/// `CKRecord`s and back. The app makes one at launch (App/Sync/SyncModel.swift) in Debug builds, and in
/// Release builds while `SyncLaunch.isOnInRelease` is on (since 2026-11-29, docs/plans/sync.md).
///
/// Use: make one per launch with the app's database and a merge context, then `start()`. Nothing else is
/// needed for local edits; the engine watches `syncPending`.
public final class CloudSyncEngine: SyncEngineDriver, CKSyncEngineDelegate {
    /// The app's iCloud container (docs/spec/architecture.md).
    public static let defaultContainerIdentifier = "iCloud.com.christoforakis.starhop"
    /// The custom zone everything lives in. Named once; a new name would be a new, empty zone.
    public static let zoneName = "Starhop"

    public let coordinator: SyncCoordinator
    private let database: StarhopDatabase
    private let containerIdentifier: String
    private let zoneID: CKRecordZone.ID
    private let engine = Mutex<CKSyncEngine?>(nil)
    private let watcher = Mutex<AnyDatabaseCancellable?>(nil)
    private let journalEntries = Mutex<[String]>([])
    private let eventCounts = Mutex<[String: Int]>([:])

    /// The last 200 events from CloudKit, one line each, oldest first, with any error's code: for the
    /// two-device soak (App/Debug/SoakDriver.swift). Nothing reads it to decide anything.
    public var journal: [String] {
        journalEntries.withLock { $0 }
    }

    /// How many of each event this engine has handled (`"didFetchChanges"`, `"sentRecordZoneChanges"`,
    /// ...), for the soak to tell when a fetch or a send has finished.
    public func count(of event: String) -> Int {
        eventCounts.withLock { $0[event] ?? 0 }
    }

    private func note(_ kind: String, _ detail: String) {
        let line = detail.isEmpty ? kind : "\(kind) \(detail)"
        let stamp = Date().formatted(.iso8601.time(includingFractionalSeconds: true))
        journalEntries.withLock { entries in
            entries.append("\(stamp) \(line)")
            if entries.count > 200 { entries.removeFirst(entries.count - 200) }
        }
        eventCounts.withLock { $0[kind, default: 0] += 1 }
    }

    public init(
        database: StarhopDatabase,
        containerIdentifier: String = CloudSyncEngine.defaultContainerIdentifier,
        context: SyncMergeContext
    ) {
        self.database = database
        self.containerIdentifier = containerIdentifier
        self.zoneID = CKRecordZone.ID(zoneName: Self.zoneName, ownerName: CKCurrentUserDefaultName)
        self.coordinator = SyncCoordinator(database: database, context: context)
        let scheduler = SyncScheduler(
            fetch: { [weak self] in try await self?.current?.fetchChanges() },
            send: { [weak self] in try await self?.current?.sendChanges() },
            hasChangesToSend: { [weak self] in
                guard let state = self?.current?.state else { return false }
                return !state.pendingRecordZoneChanges.isEmpty || !state.pendingDatabaseChanges.isEmpty
            }
        )
        schedulers.withLock { $0 = scheduler }
    }

    private let schedulers = Mutex<SyncScheduler?>(nil)

    /// When this engine fetches and sends (`SyncScheduler`).
    public var scheduler: SyncScheduler? {
        schedulers.withLock { $0 }
    }

    /// Fetches, then sends what's waiting: at launch (`start()` does it) and when the app comes to the front.
    public func syncNow() async {
        await scheduler?.syncNow()
    }

    /// Starts syncing: the engine from its saved state, the coordinator attached, local changes watched,
    /// and a first fetch and send (`SyncScheduler`, which fetches and sends from here).
    public func start() async throws {
        // The sample sky never reaches iCloud: refused before anything of CloudKit's is made.
        guard !database.isSampleSky else { throw SampleSkyRefusal.sync }
        let state = try await coordinator.savedEngineState().flatMap(Self.decodeState)
        // The coordinator knows its engine before the engine exists, so an event it sends at once lands.
        await coordinator.connect(self)
        makeEngine(state: state)
        try await coordinator.attach(self, isFresh: state == nil)
        // The engine reports sign-ins as they happen; this covers a launch where it doesn't (a library that
        // never synced, or an account changed while sync was off).
        let container = CKContainer(identifier: containerIdentifier)
        if let status = try? await container.accountStatus() {
            await coordinator.accountAvailable(status == .available)
            if status == .available, let user = try? await container.userRecordID() {
                // The soak compares the two devices' accounts by this prefix of the user record name.
                note("account", "available user=\(user.recordName.prefix(10))")
                try await coordinator.confirmAccount(user.recordName)
            } else {
                note("account", "status=\(status.rawValue)")
            }
        } else {
            note("account", "status unreadable")
        }
        let coordinator = coordinator
        let observation = DatabaseRegionObservation(tracking: Table(SyncTables.pending))
        let cancellable = observation.start(in: database.writer, onError: { _ in }, onChange: { _ in
            Task { try? await coordinator.localChangesDidCommit() }
        })
        watcher.withLock { $0 = cancellable }
        // The launch's fetch: whatever the other device did while this app was closed. Not awaited, so the
        // status row doesn't wait on the network.
        let scheduler = scheduler
        Task { await scheduler?.syncNow() }
    }

    /// Stops watching and cancels what's in flight. Pending changes stay in the database.
    public func stop() async {
        watcher.withLock { $0 = nil }
        await scheduler?.stop()
        let current = engine.withLock { $0 }
        await current?.cancelOperations()
    }

    private func makeEngine(state: CKSyncEngine.State.Serialization?) {
        let container = CKContainer(identifier: containerIdentifier)
        var configuration = CKSyncEngine.Configuration(
            database: container.privateCloudDatabase, stateSerialization: state, delegate: self
        )
        // Fetches and sends are `SyncScheduler`'s: with automatic sync, CKSyncEngine fetches only after a
        // push, never at launch, and its fetchChanges() doesn't ask the server.
        configuration.automaticallySync = false
        engine.withLock { $0 = CKSyncEngine(configuration) }
    }

    private var current: CKSyncEngine? {
        engine.withLock { $0 }
    }

    /// For the soak: the engine's own bookkeeping, and what Starhop's zone holds on the server, read
    /// directly with no change token. Lines of text; it changes nothing.
    public func probe() async -> [String] {
        var lines: [String] = []
        if let engine = current {
            let state = engine.state
            lines.append("engine pending records=\(state.pendingRecordZoneChanges.count) database=\(state.pendingDatabaseChanges.count) untracked=\(state.hasPendingUntrackedChanges)")
        }
        let database = CKContainer(identifier: containerIdentifier).privateCloudDatabase
        do {
            let zones = try await database.allRecordZones()
            lines.append("zones on the server: \(zones.map(\.zoneID.zoneName))")
        } catch {
            lines.append("listing zones failed: \(error)")
        }
        do {
            var token: CKServerChangeToken?
            var count = 0
            var ideas: [String] = []
            var more = true
            while more {
                let result = try await database.recordZoneChanges(inZoneWith: zoneID, since: token)
                count += result.modificationResultsByID.count
                ideas += result.modificationResultsByID.keys.map(\.recordName).filter { $0.hasPrefix("idea:") }
                token = result.changeToken
                more = result.moreComing
            }
            lines.append("records in the zone: \(count); ideas: \(ideas.sorted())")
        } catch {
            lines.append("reading the zone failed: \(error)")
        }
        if let engine = current {
            for (name, options) in [
                ("all", CKSyncEngine.FetchChangesOptions()),
                ("zone", CKSyncEngine.FetchChangesOptions(scope: .zoneIDs([zoneID]))),
            ] {
                let start = Date()
                do {
                    try await engine.fetchChanges(options)
                    lines.append("fetchChanges(\(name)) returned in \(Date().timeIntervalSince(start))s")
                } catch {
                    lines.append("fetchChanges(\(name)) threw after \(Date().timeIntervalSince(start))s: \(error)")
                }
            }
        }
        return lines
    }

    // MARK: - SyncEngineDriver

    public var pendingChanges: [SyncPendingChange] {
        guard let current else { return [] }
        return current.state.pendingRecordZoneChanges.compactMap { change in
            switch change {
            case let .saveRecord(id) where id.zoneID == zoneID: .save(id.recordName)
            case let .deleteRecord(id) where id.zoneID == zoneID: .delete(id.recordName)
            default: nil
            }
        }
    }

    /// Hands changes to the engine and sends them soon (`SyncScheduler`; automatic sync is off). Called from
    /// inside the engine's events too, so the send runs on its own task, never inside the event.
    public func add(_ changes: [SyncPendingChange]) {
        current?.state.add(pendingRecordZoneChanges: changes.map(engineChange))
        sendSoon()
    }

    public func remove(_ changes: [SyncPendingChange]) {
        current?.state.remove(pendingRecordZoneChanges: changes.map(engineChange))
    }

    public func addZoneSave() {
        current?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
        sendSoon()
    }

    private func sendSoon() {
        let scheduler = scheduler
        Task { await scheduler?.sendSoon() }
    }

    /// Fetches from the server now, one fetch at a time (a push, the soak). Returns when it's applied.
    public func fetchChanges() async throws {
        await scheduler?.fetchNow()
    }

    public func sendChanges() async throws {
        try await current?.sendChanges()
    }

    /// A fresh engine fetches nothing by itself with automatic sync off, so this starts its full fetch
    /// (on its own task: this runs inside the coordinator, sometimes inside an event).
    public func restartFromScratch() async {
        await current?.cancelOperations()
        makeEngine(state: nil)
        let scheduler = scheduler
        Task { await scheduler?.syncNow() }
    }

    private func engineChange(_ change: SyncPendingChange) -> CKSyncEngine.PendingRecordZoneChange {
        switch change {
        case let .save(name): .saveRecord(CKRecord.ID(recordName: name, zoneID: zoneID))
        case let .delete(name): .deleteRecord(CKRecord.ID(recordName: name, zoneID: zoneID))
        }
    }

    // MARK: - CKSyncEngineDelegate

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        // Events from an engine replaced by a restart are stale.
        guard syncEngine === current else { return }
        let (kind, detail) = Self.describe(event)
        note(kind, detail)
        guard let translated = translate(event) else { return }
        await coordinator.handle(translated)
    }

    public func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let scope = context.options.scope
        let changes = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }
        guard !changes.isEmpty else { return nil }
        let coordinator = coordinator, zoneID = zoneID
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: changes) { recordID in
            guard let record = try? await coordinator.recordToSave(named: recordID.recordName) else {
                // Nothing to send (settled by a merge, gone, or held back). The engine keeps a change the
                // provider returns nil for, so drop it here, as Apple's sample does; anything real is still
                // in the database and is handed over again.
                syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
                return nil
            }
            return record.makeCKRecord(zoneID: zoneID)
        }
    }

    /// One line for the journal: the event's name, and what it carried (record names, capped, and errors).
    static func describe(_ event: CKSyncEngine.Event) -> (String, String) {
        func names(_ list: [String]) -> String {
            list.count <= 12 ? list.joined(separator: ",") : list.prefix(12).joined(separator: ",") + ",+\(list.count - 12)"
        }
        func error(_ error: CKError) -> String {
            "\(error.code.rawValue) \(error.localizedDescription)"
        }
        switch event {
        case .stateUpdate:
            return ("stateUpdate", "")
        case let .accountChange(change):
            switch change.changeType {
            case .signIn: return ("accountChange", "signIn")
            case .signOut: return ("accountChange", "signOut")
            case .switchAccounts: return ("accountChange", "switchAccounts")
            @unknown default: return ("accountChange", "unknown")
            }
        case let .fetchedDatabaseChanges(changes):
            return ("fetchedDatabaseChanges", "modified=\(changes.modifications.count) deleted=\(changes.deletions.count)")
        case let .fetchedRecordZoneChanges(changes):
            let modified = changes.modifications.map(\.record.recordID.recordName)
            let deleted = changes.deletions.map(\.recordID.recordName)
            return ("fetchedRecordZoneChanges", "modified=\(modified.count)[\(names(modified))] deleted=\(deleted.count)[\(names(deleted))]")
        case let .sentDatabaseChanges(sent):
            let failed = sent.failedZoneSaves.map { "\($0.zone.zoneID.zoneName): \(error($0.error))" }
            return ("sentDatabaseChanges", "savedZones=\(sent.savedZones.count) failedZoneSaves=\(failed)")
        case let .sentRecordZoneChanges(sent):
            let saved = sent.savedRecords.map(\.recordID.recordName)
            let failedSaves = sent.failedRecordSaves.prefix(12).map { "\($0.record.recordID.recordName): \(error($0.error))" }
            let failedDeletes = sent.failedRecordDeletes.prefix(12).map { "\($0.key.recordName): \(error($0.value))" }
            return ("sentRecordZoneChanges", "saved=\(saved.count)[\(names(saved))] failedSaves=\(sent.failedRecordSaves.count)\(failedSaves) deleted=\(sent.deletedRecordIDs.count) failedDeletes=\(sent.failedRecordDeletes.count)\(failedDeletes)")
        case .willFetchChanges: return ("willFetchChanges", "")
        case .willFetchRecordZoneChanges: return ("willFetchRecordZoneChanges", "")
        case .didFetchRecordZoneChanges: return ("didFetchRecordZoneChanges", "")
        case .didFetchChanges: return ("didFetchChanges", "")
        case .willSendChanges: return ("willSendChanges", "")
        case .didSendChanges: return ("didSendChanges", "")
        @unknown default: return ("unknownEvent", "")
        }
    }

    private func translate(_ event: CKSyncEngine.Event) -> SyncEvent? {
        switch event {
        case let .stateUpdate(update):
            return (try? JSONEncoder().encode(update.stateSerialization)).map(SyncEvent.stateUpdate)
        case let .accountChange(change):
            switch change.changeType {
            case let .signIn(user):
                return .accountChange(.signIn(currentUser: user.recordName))
            case let .signOut(user):
                return .accountChange(.signOut(previousUser: user.recordName))
            case let .switchAccounts(previous, user):
                return .accountChange(.switchAccounts(previousUser: previous.recordName, currentUser: user.recordName))
            @unknown default:
                return nil
            }
        case let .fetchedDatabaseChanges(changes):
            guard let deletion = changes.deletions.first(where: { $0.zoneID == zoneID }) else { return nil }
            switch deletion.reason {
            case .deleted: return .zoneDeleted(.deleted)
            case .purged: return .zoneDeleted(.purged)
            case .encryptedDataReset: return .zoneDeleted(.encryptedDataReset)
            @unknown default: return .zoneDeleted(.purged)
            }
        case let .fetchedRecordZoneChanges(changes):
            let modified = changes.modifications.map(\.record).filter { $0.recordID.zoneID == zoneID }.map(SyncRecord.init)
            let deleted = changes.deletions.filter { $0.recordID.zoneID == zoneID }.map {
                SyncRecordDeletion(recordName: $0.recordID.recordName, recordType: $0.recordType)
            }
            return .fetchedRecordChanges(modified: modified, deleted: deleted)
        case let .sentRecordZoneChanges(sent):
            return .sentRecordChanges(
                saved: sent.savedRecords.filter { $0.recordID.zoneID == zoneID }.map(SyncRecord.init),
                failedSaves: sent.failedRecordSaves.filter { $0.record.recordID.zoneID == zoneID }.map {
                    ($0.record.recordID.recordName, Self.failure($0.error))
                },
                deleted: sent.deletedRecordIDs.filter { $0.zoneID == zoneID }.map(\.recordName),
                failedDeletes: sent.failedRecordDeletes.filter { $0.key.zoneID == zoneID }.map {
                    ($0.key.recordName, Self.failure($0.value))
                }
            )
        case .didFetchChanges:
            return .didFetchChanges
        case .sentDatabaseChanges, .willFetchChanges, .willFetchRecordZoneChanges, .didFetchRecordZoneChanges,
             .willSendChanges, .didSendChanges:
            return nil
        @unknown default:
            return nil
        }
    }

    static func failure(_ error: CKError) -> SyncFailure {
        switch error.code {
        case .serverRecordChanged:
            .serverRecordChanged(error.serverRecord.map(SyncRecord.init))
        case .zoneNotFound:
            .zoneNotFound
        case .userDeletedZone:
            .zoneDeletedByPerson
        case .unknownItem:
            .unknownItem
        case .quotaExceeded:
            .quotaExceeded
        case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .requestRateLimited,
             .notAuthenticated, .operationCancelled, .accountTemporarilyUnavailable:
            .retryable
        default:
            .other(error.code.rawValue)
        }
    }

    static func decodeState(_ data: Data) -> CKSyncEngine.State.Serialization? {
        try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: data)
    }
}

// MARK: - Records

extension SyncRecord {
    /// A fetched or saved `CKRecord`: every field this mapping can carry, and the system fields archived.
    public init(_ record: CKRecord) {
        var fields: SyncFields = [:]
        for key in record.allKeys() {
            if let value = record.object(forKey: key).flatMap(SyncValue.init(cloudKitValue:)) {
                fields[key] = value
            }
        }
        self.init(
            recordType: record.recordType, recordName: record.recordID.recordName, fields: fields,
            systemFields: Self.archiveSystemFields(of: record)
        )
    }

    /// The `CKRecord` to save: the server's copy as last known (its system fields, so CloudKit can tell a
    /// conflict) with this record's fields set on it. Only those fields count as changed, so only they
    /// are sent, and fields from newer builds stay as the server has them.
    public func makeCKRecord(zoneID: CKRecordZone.ID) -> CKRecord {
        let recordID = CKRecord.ID(recordName: recordName, zoneID: zoneID)
        let known = systemFields.flatMap(Self.unarchiveSystemFields).flatMap { $0.recordID == recordID ? $0 : nil }
        let record = known ?? CKRecord(recordType: recordType, recordID: recordID)
        for (key, value) in fields.sorted(by: { $0.key < $1.key }) {
            record[key] = value.cloudKitValue
        }
        return record
    }

    static func archiveSystemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    static func unarchiveSystemFields(_ data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }
}

extension SyncValue {
    /// A CloudKit field value: strings, numbers (integer or double, as stored) and bytes. Anything else (an
    /// asset, a reference, a list) isn't a type this mapping writes, and is left out.
    init?(cloudKitValue value: any __CKRecordObjCValue) {
        if let string = value as? String {
            self = .string(string)
        } else if let number = value as? NSNumber {
            self = CFNumberIsFloatType(number) ? .double(number.doubleValue) : .int(number.int64Value)
        } else if let data = value as? Data {
            self = .bytes(data)
        } else if let date = value as? Date {
            self = .int(Int64((date.timeIntervalSince1970 * 1000).rounded()))
        } else {
            return nil
        }
    }

    var cloudKitValue: (any __CKRecordObjCValue)? {
        switch self {
        case let .int(int): NSNumber(value: int)
        case let .double(double): NSNumber(value: double)
        case let .string(string): string as NSString
        case let .bytes(data): data as NSData
        case .null: nil
        }
    }
}
