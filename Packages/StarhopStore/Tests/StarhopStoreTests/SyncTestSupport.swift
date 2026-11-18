import Foundation
import GRDB
import StarhopCore
import Synchronization
@testable import StarhopStore

/// A clock the tests move by hand.
final class TestClock: Sendable {
    private let current: Mutex<Date>

    init(_ date: Date = StoreFixture.date(0)) {
        current = Mutex(date)
    }

    var now: Date {
        current.withLock { $0 }
    }

    func advance(_ seconds: TimeInterval) {
        current.withLock { $0 = $0.addingTimeInterval(seconds) }
    }

    /// The current time, then a second on: each edit made with it is later than the one before.
    func tick() -> Date {
        current.withLock { date in
            date = date.addingTimeInterval(1)
            return date
        }
    }
}

/// iCloud's private database as CloudKit behaves for one zone: change tags, conflicts on a stale tag or on
/// creating a record that exists, only the sent fields written, a change feed with tokens, a full quota,
/// and a zone that can go missing.
actor FakeCloud {
    struct Stored {
        var recordType: String
        var fields: SyncFields
        var tag: Int
    }

    private(set) var zoneExists = false
    private(set) var records: [String: Stored] = [:]
    private var log: [(seq: Int, name: String, recordType: String)] = []
    private var seq = 0
    var quotaFull = false
    /// How many record saves and deletes the server took, for checking nothing echoes.
    private(set) var writes = 0

    func setQuotaFull(_ full: Bool) {
        quotaFull = full
    }

    func saveZone() {
        zoneExists = true
    }

    /// The zone and every record in it go, as a Development reset or a lost zone does.
    func loseZone() {
        zoneExists = false
        records = [:]
    }

    static func systemFields(tag: Int, name: String) -> Data {
        Data("fake|\(tag)|\(name)".utf8)
    }

    static func tag(of systemFields: Data?) -> Int? {
        guard let systemFields else { return nil }
        let parts = String(decoding: systemFields, as: UTF8.self).split(separator: "|")
        return parts.count == 3 ? Int(parts[1]) : nil
    }

    func record(_ name: String) -> SyncRecord? {
        records[name].map { stored in
            SyncRecord(
                recordType: stored.recordType, recordName: name, fields: stored.fields,
                systemFields: Self.systemFields(tag: stored.tag, name: name)
            )
        }
    }

    func save(_ incoming: SyncRecord) -> Result<SyncRecord, SyncFailure> {
        guard zoneExists else { return .failure(.zoneNotFound) }
        guard !quotaFull else { return .failure(.quotaExceeded) }
        let name = incoming.recordName
        var stored: Stored
        if let existing = records[name] {
            guard Self.tag(of: incoming.systemFields) == existing.tag else {
                return .failure(.serverRecordChanged(record(name)))
            }
            stored = existing
            stored.tag += 1
        } else {
            guard incoming.systemFields == nil else { return .failure(.unknownItem) }
            stored = Stored(recordType: incoming.recordType, fields: [:], tag: 1)
        }
        for (key, value) in incoming.fields {
            stored.fields[key] = value == .null ? nil : value
        }
        records[name] = stored
        seq += 1
        log.append((seq, name, stored.recordType))
        writes += 1
        // Like CloudKit, the saved record carries what was sent, with new system fields.
        return .success(SyncRecord(
            recordType: stored.recordType, recordName: name, fields: incoming.fields,
            systemFields: Self.systemFields(tag: stored.tag, name: name)
        ))
    }

    func delete(_ name: String) -> SyncFailure? {
        guard zoneExists else { return .zoneNotFound }
        guard let existing = records.removeValue(forKey: name) else { return .unknownItem }
        seq += 1
        log.append((seq, name, existing.recordType))
        writes += 1
        return nil
    }

    /// Everything changed since `token`: each record's latest copy, or its deletion.
    func changes(since token: Int) -> (modified: [SyncRecord], deleted: [SyncRecordDeletion], token: Int) {
        var latest: [String: String] = [:]
        var order: [String] = []
        for entry in log where entry.seq > token {
            if latest[entry.name] == nil { order.append(entry.name) }
            latest[entry.name] = entry.recordType
        }
        var modified: [SyncRecord] = []
        var deleted: [SyncRecordDeletion] = []
        for name in order {
            if let record = record(name) {
                modified.append(record)
            } else {
                deleted.append(SyncRecordDeletion(recordName: name, recordType: latest[name]!))
            }
        }
        return (modified, deleted, seq)
    }
}

/// `CKSyncEngine` as the coordinator sees it: pending changes it holds (in order, each once), a zone save,
/// batches built by asking the delegate for each record, and the events after each send and fetch.
final class FakeEngine: SyncEngineDriver, @unchecked Sendable {
    private struct State {
        var pending: [SyncPendingChange] = []
        var zoneSave = false
        var token = 0
        /// Which engine this is: a restart makes a new one, and the old one's fetch doesn't finish.
        var generation = 0
    }

    private let clouds: Mutex<FakeCloud>
    let account: Mutex<String?>
    private let state = Mutex(State())
    weak var coordinator: SyncCoordinator?
    /// The most records one batch carries, small so tests cover several batches.
    let batchSize: Int
    /// Runs after a batch is built and before it reaches iCloud: an edit made while a save is in flight.
    let beforeSending = Mutex<(@Sendable () async throws -> Void)?>(nil)

    init(cloud: FakeCloud, account: String?, batchSize: Int = 50) {
        self.clouds = Mutex(cloud)
        self.account = Mutex(account)
        self.batchSize = batchSize
    }

    var cloud: FakeCloud {
        clouds.withLock { $0 }
    }

    /// Another iCloud account: its own private database.
    func signIn(as user: String, cloud: FakeCloud) {
        account.withLock { $0 = user }
        clouds.withLock { $0 = cloud }
        state.withLock { $0 = State(generation: $0.generation + 1) }
    }

    var pendingChanges: [SyncPendingChange] {
        state.withLock { $0.pending }
    }

    func add(_ changes: [SyncPendingChange]) {
        state.withLock { state in
            for change in changes where !state.pending.contains(change) {
                state.pending.append(change)
            }
        }
    }

    func remove(_ changes: [SyncPendingChange]) {
        let removing = Set(changes)
        state.withLock { $0.pending.removeAll { removing.contains($0) } }
    }

    func addZoneSave() {
        state.withLock { $0.zoneSave = true }
    }

    var hasZoneSave: Bool {
        state.withLock { $0.zoneSave }
    }

    func sendChanges() async throws {
        guard let coordinator, account.withLock({ $0 }) != nil else { return }
        for _ in 0..<50 {
            if state.withLock({ $0.zoneSave }) {
                await cloud.saveZone()
                state.withLock { $0.zoneSave = false }
            }
            let batch = state.withLock { state -> [SyncPendingChange] in
                let batch = Array(state.pending.prefix(batchSize))
                state.pending.removeFirst(batch.count)
                return batch
            }
            guard !batch.isEmpty else { return }
            var saved: [SyncRecord] = []
            var failedSaves: [(recordName: String, failure: SyncFailure)] = []
            var deleted: [String] = []
            var failedDeletes: [(recordName: String, failure: SyncFailure)] = []
            var records: [SyncRecord] = []
            for case let .save(name) in batch {
                if let record = try await coordinator.recordToSave(named: name) {
                    records.append(record)
                }
            }
            if let hook = beforeSending.withLock({ $0 }) {
                try await hook()
            }
            let cloud = cloud
            for record in records {
                switch await cloud.save(record) {
                case let .success(record): saved.append(record)
                case let .failure(failure): failedSaves.append((record.recordName, failure))
                }
            }
            for case let .delete(name) in batch {
                if let failure = await cloud.delete(name) {
                    failedDeletes.append((name, failure))
                } else {
                    deleted.append(name)
                }
            }
            await coordinator.handle(.sentRecordChanges(
                saved: saved, failedSaves: failedSaves, deleted: deleted, failedDeletes: failedDeletes
            ))
        }
    }

    func fetchChanges() async throws {
        guard let coordinator, account.withLock({ $0 }) != nil else { return }
        let (token, generation) = state.withLock { ($0.token, $0.generation) }
        let changes = await cloud.changes(since: token)
        if !changes.modified.isEmpty || !changes.deleted.isEmpty {
            await coordinator.handle(.fetchedRecordChanges(modified: changes.modified, deleted: changes.deleted))
        }
        // Like CKSyncEngine, the changes count as delivered whatever the delegate made of them.
        let same = state.withLock { state -> Bool in
            guard state.generation == generation else { return false }
            state.token = changes.token
            return true
        }
        guard same else { return }
        await coordinator.handle(.stateUpdate(Data("token:\(changes.token)".utf8)))
        await coordinator.handle(.didFetchChanges)
    }

    /// Starts a new engine on the saved state, as a relaunch does: nothing pending, the token from `state`.
    func relaunch(state saved: Data?) {
        let token = saved.flatMap { Int(String(decoding: $0, as: UTF8.self).dropFirst("token:".count)) } ?? 0
        state.withLock { $0 = State(token: token, generation: $0.generation + 1) }
    }

    func restartFromScratch() async {
        state.withLock { $0 = State(generation: $0.generation + 1) }
        if let user = account.withLock({ $0 }) {
            await coordinator?.handle(.accountChange(.signIn(currentUser: user)))
        }
    }
}

/// One device: its own library database, coordinator and engine, on a shared fake iCloud.
struct Device {
    let name: String
    let database: StarhopDatabase
    let coordinator: SyncCoordinator
    let engine: FakeEngine
    let clock: TestClock

    static let copyName: @Sendable (String) -> String = { "\($0) (conflict copy)" }

    /// A device signed in to `account`, started as `CloudSyncEngine.start()` starts: the engine on the
    /// saved state, and a sign-in when it starts fresh. Pass `database` to relaunch on an existing library.
    static func make(
        _ name: String, cloud: FakeCloud, clock: TestClock, account: String? = "user-1", batchSize: Int = 50,
        database: StarhopDatabase? = nil
    ) async throws -> Device {
        let database = try database ?? StarhopDatabase.inMemory()
        let context = SyncMergeContext(now: { clock.now }, conflictCopyName: copyName)
        let coordinator = SyncCoordinator(database: database, context: context)
        let engine = FakeEngine(cloud: cloud, account: account, batchSize: batchSize)
        engine.coordinator = coordinator
        let saved = try await coordinator.savedEngineState()
        engine.relaunch(state: saved)
        await coordinator.connect(engine)
        try await coordinator.attach(engine, isFresh: saved == nil)
        if let account, saved == nil {
            await coordinator.handle(.accountChange(.signIn(currentUser: account)))
        }
        return Device(name: name, database: database, coordinator: coordinator, engine: engine, clock: clock)
    }

    var editor: LibraryEditor {
        database.editor
    }

    /// What the app does: hands new local changes over, sends, fetches, and sends what the fetch merged.
    func sync() async throws {
        try await coordinator.localChangesDidCommit()
        try await engine.sendChanges()
        try await engine.fetchChanges()
        try await engine.sendChanges()
    }

    func pendingCount() throws -> Int {
        try database.sync.pendingCount()
    }

    func song(_ id: String) throws -> Song? {
        try database.reader.read { db in try SongRepository.row(db, id: id) }
    }

    func transition(_ id: String) throws -> Transition? {
        try database.reader.read { db in try TransitionRepository.row(db, id: id) }
    }

    func liveSongIDs() throws -> [String] {
        try database.songs.songs().map(\.id).sorted()
    }
}

/// Syncs every device in turn until nothing is left to send anywhere.
func settle(_ devices: Device...) async throws {
    for _ in 0..<4 {
        for device in devices {
            try await device.sync()
        }
        var pending = 0
        for device in devices {
            pending += try device.pendingCount()
        }
        if pending == 0 { break }
    }
    for device in devices {
        try await device.sync()
    }
}

/// A song with the IDs a catalog match gives it.
func catalogSong(_ number: Int, title: String, artist: String = "Artist", isrc: String? = nil, at date: Date) -> Song {
    Song(
        id: SongID.appleMusic(String(number)), title: title, artist: artist, isrc: isrc, appleMusicId: String(number),
        addedAt: date
    )
}
