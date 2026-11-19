import Foundation
import GRDB
import StarhopCore
import Synchronization
import Testing
@testable import StarhopStore

/// The cases a review of the engine found, and builds that don't share one set of enum cases.
@Suite("Sync: edge cases")
struct SyncEdgeCaseTests {
    let cloud = FakeCloud()
    let clock = TestClock()

    func devices() async throws -> (phone: Device, mac: Device) {
        (
            try await Device.make("phone", cloud: cloud, clock: clock),
            try await Device.make("mac", cloud: cloud, clock: clock)
        )
    }

    func shared(_ phone: Device, _ mac: Device) async throws -> String {
        try phone.editor.addSongs([catalogSong(1, title: "Ritual", at: clock.now), catalogSong(2, title: "Saving Up", at: clock.now)], at: clock.tick())
        let id = try phone.editor.addTransition(from: "am:1", to: "am:2", at: clock.tick()).transition.id
        try await settle(phone, mac)
        return id
    }

    @Test("Signing out and back in keeps the merge bases, so the other device's edits meanwhile stand")
    func signOutKeepsBases() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        try phone.editor.updateTransition(id: id, at: clock.tick()) { $0.rating = 4; $0.notes = "A\nB"; $0.technique = .echo }
        try await settle(phone, mac)

        await phone.coordinator.handle(.accountChange(.signOut(previousUser: "user-1")))
        try mac.editor.updateTransition(id: id, at: clock.tick()) { $0.rating = 2; $0.notes = "A"; $0.technique = .cut }
        try await mac.sync()
        try phone.editor.updateTransition(id: id, at: clock.tick()) { $0.bars = 16 }

        // Back in to the same account: CKSyncEngine starts afresh and everything goes up whole.
        phone.engine.signIn(as: "user-1", cloud: cloud)
        await phone.coordinator.handle(.accountChange(.signIn(currentUser: "user-1")))
        try await settle(phone, mac)
        for device in [phone, mac] {
            let transition = try #require(try device.transition(id))
            #expect(transition.rating == 2, "the Mac lowered it; the phone's stale 4 isn't an edit")
            #expect(transition.notes == "A", "the line the Mac deleted stays deleted")
            #expect(transition.technique == .cut)
            #expect(transition.bars == 16, "the phone's own edit while signed out")
        }
    }

    @Test("A record added again while another device's purge is on its way survives the purge")
    func purgeRace() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        try phone.editor.deleteTransition(id: id, at: clock.tick())
        try await settle(phone, mac)
        clock.advance(31 * 86_400)

        try await mac.engine.fetchChanges()
        #expect(try mac.transition(id) == nil, "purged on the Mac; its delete is waiting to go")
        try phone.editor.addTransition(
            from: "am:1", to: "am:2", filling: Transition(from: "am:1", to: "am:2", notes: "Back again"), at: clock.tick()
        )
        try await phone.coordinator.localChangesDidCommit()
        try await phone.engine.sendChanges()
        try await mac.engine.sendChanges()
        #expect(await cloud.record(SyncRecordName.make(.transition, id: id)) == nil, "the purge deleted the phone's copy")

        try await settle(phone, mac)
        for device in [phone, mac] {
            #expect(try device.transition(id)?.notes == "Back again", "\(device.name)")
            #expect(try device.transition(id)?.isDeleted == false, "\(device.name)")
        }
    }

    @Test("A fetch that fails to apply is fetched again in full at the next launch")
    func failedApplyRefetches() async throws {
        let (phone, mac) = try await devices()
        try phone.editor.addSongs([catalogSong(1, title: "Fine", at: clock.now), catalogSong(666, title: "Boom", at: clock.now)], at: clock.tick())
        try await phone.sync()
        try await mac.database.writer.write { db in
            try db.execute(sql: "CREATE TRIGGER testBoom BEFORE INSERT ON song WHEN NEW.id = 'am:666' BEGIN SELECT RAISE(ABORT, 'boom'); END")
        }
        try await mac.sync()
        #expect(try mac.liveSongIDs().isEmpty, "the batch rolled back whole")
        let lastError = await mac.coordinator.lastError
        #expect(lastError?.contains("boom") == true)
        #expect(try mac.database.sync.needsRefetch())
        #expect(try await mac.coordinator.savedEngineState() == nil)
        // A clean fetch that isn't a full one doesn't settle it.
        try await mac.sync()
        #expect(try mac.database.sync.needsRefetch())

        try await mac.database.writer.write { db in try db.execute(sql: "DROP TRIGGER testBoom") }
        let relaunched = try await Device.make("mac", cloud: cloud, clock: clock, database: mac.database)
        try await relaunched.sync()
        #expect(try relaunched.liveSongIDs() == ["am:1", "am:666"])
        #expect(try !relaunched.database.sync.needsRefetch())
        #expect(try await relaunched.coordinator.savedEngineState() != nil)
    }

    @Test("Cases a newer build added are kept: the record isn't dropped, the raw values stay, nothing is sent back")
    func newerBuildsCases() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        let later = Int64(EpochMilliseconds.milliseconds(clock.tick()))

        // What a newer build on the phone saves.
        var song = try #require(await cloud.record("am:1"))
        song.fields = [
            "durationMs": .int(200_000), "durationSource": .string("tidal"),
            "bpm": .string(#"{"candidates":[124],"confidence":0.9,"date":1794774120000,"source":"tidalAnalysis","value":124}"#),
            "origin": .string(#"{"alternatives":[],"kind":"tidalPlaylist"}"#), "updatedAt": .int(later),
        ]
        _ = await cloud.save(song)
        let name = SyncRecordName.make(.transition, id: id)
        var transition = try #require(await cloud.record(name))
        transition.fields = ["technique": .string("scratch"), "status": .string("rehearsed"), "updatedAt": .int(later)]
        _ = await cloud.save(transition)

        try await mac.sync()
        let read = try #require(try mac.song("am:1"))
        #expect(read.durationMs == 200_000 && read.durationSource == nil)
        #expect(read.bpm?.value == 124 && read.bpm?.source == .web)
        #expect(read.origin?.kind == .manual)
        let readTransition = try #require(try mac.transition(id))
        #expect(readTransition.technique == nil && readTransition.status == .idea)
        let (durationSource, bpm) = try await mac.database.reader.read { db -> (String?, String?) in
            let row = try Row.fetchOne(db, sql: "SELECT durationSource, bpm FROM song WHERE id = 'am:1'")
            return (row?["durationSource"], row?["bpm"])
        }
        #expect(durationSource == "tidal", "the raw value stays in the row")
        #expect(bpm?.contains("tidalAnalysis") == true)
        #expect(try mac.pendingCount() == 0, "reading a case it doesn't know isn't an edit")

        // The older build's own edits go up alone; the newer build's values stay in iCloud.
        try mac.editor.editSong(id: "am:1", at: clock.tick()) { $0.energyOverride = 7 }
        try mac.editor.updateTransition(id: id, at: clock.tick()) { $0.notes = "Edited on the old build" }
        try await mac.sync()
        let storedSong = try #require(await cloud.record("am:1")).fields
        #expect(storedSong["durationSource"] == .string("tidal"))
        #expect(storedSong["bpm"]?.stringValue?.contains("tidalAnalysis") == true)
        #expect(storedSong["energyOverride"] == .int(7))
        let storedTransition = try #require(await cloud.record(name)).fields
        #expect(storedTransition["technique"] == .string("scratch") && storedTransition["status"] == .string("rehearsed"))
        #expect(storedTransition["notes"] == .string("Edited on the old build"))
    }

    @Test("An account confirmed at launch, with no sign-in from the engine, uploads a library that never synced")
    func confirmedAccount() async throws {
        let ipad = try await Device.make("ipad", cloud: cloud, clock: clock, account: nil)
        try ipad.editor.addSongs([catalogSong(1, title: "Before sync", at: clock.now)], at: clock.tick())
        #expect(try await ipad.coordinator.status == .signedOut)

        ipad.engine.signIn(as: "user-1", cloud: cloud)
        try await ipad.coordinator.confirmAccount("user-1")
        #expect(try await ipad.coordinator.status == .on)
        try await ipad.sync()
        #expect(await cloud.records.count == 1)

        // The same account at the next launch changes nothing; another one pauses for the person.
        try await ipad.coordinator.confirmAccount("user-1")
        #expect(try await ipad.coordinator.status == .on)
        try await ipad.coordinator.confirmAccount("user-2")
        #expect(try await ipad.coordinator.status == .paused(.accountChanged(newAccountID: "user-2")))
    }

    @Test("A send's saves land in one transaction, so syncPending's observers fire once, not once a record")
    func savesLandTogether() async throws {
        let clock = TestClock()
        let device = try await Device.make("phone", cloud: FakeCloud(), clock: clock, batchSize: 400)
        try device.database.sourceImporter.importSongs((1...400).map { catalogSong($0, title: "Song \($0)", at: clock.now) }, at: clock.tick())
        try await device.coordinator.localChangesDidCommit()
        var saved: [SyncRecord] = []
        for case let .save(name) in device.engine.pendingChanges {
            if let record = try await device.coordinator.recordToSave(named: name) {
                saved.append(SyncRecord(
                    recordType: record.recordType, recordName: name, fields: record.fields,
                    systemFields: FakeCloud.systemFields(tag: 1, name: name)
                ))
            }
        }
        #expect(saved.count == 400)
        let commits = Mutex(0)
        let observation = DatabaseRegionObservation(tracking: Table(SyncTables.pending))
            .start(in: device.database.writer, onError: { _ in }, onChange: { _ in commits.withLock { $0 += 1 } })
        defer { observation.cancel() }
        await device.coordinator.handle(.sentRecordChanges(saved: saved, failedSaves: [], deleted: [], failedDeletes: []))
        #expect(try device.pendingCount() == 0)
        #expect(await device.coordinator.lastError == nil)
        #expect(commits.withLock { $0 } == 1)
    }

    // MARK: - Back on the library's own account before the person answered

    /// The phone switches to user-2 and pauses with the question unanswered; meanwhile the Mac edits on
    /// user-1, and the phone edits too.
    func pausedOnAnotherAccount() async throws -> (phone: Device, mac: Device, id: String) {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        try phone.editor.updateTransition(id: id, at: clock.tick()) { $0.rating = 4; $0.notes = "A\nB"; $0.technique = .echo }
        try await settle(phone, mac)
        phone.engine.signIn(as: "user-2", cloud: FakeCloud())
        await phone.coordinator.handle(.accountChange(.switchAccounts(previousUser: "user-1", currentUser: "user-2")))
        #expect(try await phone.coordinator.status == .paused(.accountChanged(newAccountID: "user-2")))
        try mac.editor.updateTransition(id: id, at: clock.tick()) { $0.rating = 2; $0.notes = "A"; $0.technique = .cut }
        try await mac.sync()
        try phone.editor.updateTransition(id: id, at: clock.tick()) { $0.bars = 16 }
        return (phone, mac, id)
    }

    /// Back on user-1 there's nothing to ask, the account stays user-1, and with the bases kept both
    /// devices' edits stand.
    func expectBackOnOwnAccount(_ phone: Device, _ mac: Device, _ id: String) async throws {
        #expect(try await phone.coordinator.status == .on)
        try await phone.sync()
        try await settle(phone, mac)
        #expect(try phone.database.sync.accountID() == "user-1")
        for device in [phone, mac] {
            let transition = try #require(try device.transition(id))
            #expect(transition.rating == 2)
            #expect(transition.notes == "A")
            #expect(transition.technique == .cut)
            #expect(transition.bars == 16)
        }
    }

    @Test("Signed out of the other account and back into the library's own: the question goes, and the bases stay")
    func backBySignIn() async throws {
        let (phone, mac, id) = try await pausedOnAnotherAccount()
        await phone.coordinator.handle(.accountChange(.signOut(previousUser: "user-2")))
        phone.engine.signIn(as: "user-1", cloud: cloud)
        await phone.coordinator.handle(.accountChange(.signIn(currentUser: "user-1")))
        try await expectBackOnOwnAccount(phone, mac, id)
    }

    @Test("Switched straight back to the library's own account: no question about it")
    func backBySwitch() async throws {
        let (phone, mac, id) = try await pausedOnAnotherAccount()
        phone.engine.signIn(as: "user-1", cloud: cloud)
        await phone.coordinator.handle(.accountChange(.switchAccounts(previousUser: "user-2", currentUser: "user-1")))
        try await expectBackOnOwnAccount(phone, mac, id)
    }

    @Test("Launched on the library's own account with the question still up: it goes")
    func backAtLaunch() async throws {
        let (phone, mac, id) = try await pausedOnAnotherAccount()
        phone.engine.signIn(as: "user-1", cloud: cloud)
        try await phone.coordinator.confirmAccount("user-1")
        try await expectBackOnOwnAccount(phone, mac, id)
    }
}
