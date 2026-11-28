import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

/// Two devices, a phone and a Mac, on one fake iCloud, through the coordinator and a fake engine that
/// behaves as CKSyncEngine does: the whole path the app will take, minus CloudKit itself.
@Suite("Sync: two devices")
struct SyncTwoDeviceTests {
    let cloud = FakeCloud()
    let clock = TestClock()

    func devices(batchSize: Int = 50) async throws -> (phone: Device, mac: Device) {
        (
            try await Device.make("phone", cloud: cloud, clock: clock, batchSize: batchSize),
            try await Device.make("mac", cloud: cloud, clock: clock, batchSize: batchSize)
        )
    }

    /// Two songs and a transition between them, made on the phone and synced to the Mac.
    func shared(_ phone: Device, _ mac: Device) async throws -> String {
        try phone.editor.addSongs([catalogSong(1, title: "Ritual", at: clock.now), catalogSong(2, title: "Saving Up", at: clock.now)], at: clock.tick())
        let id = try phone.editor.addTransition(from: "am:1", to: "am:2", at: clock.tick()).transition.id
        try await settle(phone, mac)
        return id
    }

    // MARK: - Editing

    @Test("A transition jotted on the phone shows up on the Mac, and applying it sends nothing back")
    func jotArrives() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        #expect(try mac.transition(id)?.from == "am:1")
        #expect(try mac.liveSongIDs() == ["am:1", "am:2"])
        #expect(try phone.pendingCount() == 0 && mac.pendingCount() == 0)

        let writes = await cloud.writes
        try await mac.sync()
        try await phone.sync()
        #expect(await cloud.writes == writes, "no echo")
    }

    @Test("Edits to different fields on each device both survive")
    func differentFields() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        try phone.editor.updateTransition(id: id, at: clock.tick()) { $0.technique = .echo }
        try mac.editor.updateTransition(id: id, at: clock.tick()) { $0.bars = 16; $0.notes = "Wait for the vocal" }
        try await phone.sync()
        try await mac.sync()
        try await settle(phone, mac)
        for device in [phone, mac] {
            let transition = try #require(try device.transition(id))
            #expect(transition.technique == .echo, "\(device.name)")
            #expect(transition.bars == 16 && transition.notes == "Wait for the vocal", "\(device.name)")
        }
    }

    @Test("The same field on both: the later edit wins, ratings take the higher, status never goes back")
    func sameField() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        try phone.editor.updateTransition(id: id, at: clock.tick()) { $0.technique = .cut; $0.rating = 5; $0.status = .played }
        try mac.editor.updateTransition(id: id, at: clock.tick()) { $0.technique = .filter; $0.rating = 3; $0.status = .tested }
        try await phone.sync()
        try await mac.sync()
        try await settle(phone, mac)
        for device in [phone, mac] {
            let transition = try #require(try device.transition(id))
            #expect(transition.technique == .filter, "the Mac's edit is later")
            #expect(transition.rating == 5 && transition.status == .played)
        }
    }

    @Test("An edit made while its save is in flight goes up next, not lost")
    func editInFlight() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        try phone.editor.updateTransition(id: id, at: clock.tick()) { $0.rating = 2 }
        let editor = phone.editor, at = clock.tick()
        phone.engine.beforeSending.withLock { hook in
            hook = { try editor.updateTransition(id: id, at: at) { $0.notes = "Typed during the save" } }
        }
        try await phone.coordinator.localChangesDidCommit()
        try await phone.engine.sendChanges()
        phone.engine.beforeSending.withLock { $0 = nil }
        // The first save landed without the second edit; its change stayed pending and went up next.
        let stored = await cloud.record(SyncRecordName.make(.transition, id: id))
        #expect(stored?.fields["notes"] == .string("Typed during the save"))
        #expect(stored?.fields["rating"] == .int(2))
        #expect(try phone.pendingCount() == 0)
        try await settle(phone, mac)
        let transition = try #require(try mac.transition(id))
        #expect(transition.rating == 2 && transition.notes == "Typed during the save")
    }

    @Test("Settings follow the person from one device to the other")
    func settings() async throws {
        let (phone, mac) = try await devices()
        try phone.database.settings.save(SyncedSettings(keyNotation: .musical, maxPitchPercent: 8), at: clock.tick())
        try mac.database.settings.save(SyncedSettings(assumesKeyLock: false), at: clock.tick())
        try await settle(phone, mac)
        for device in [phone, mac] {
            let settings = try device.database.settings.settings()
            #expect(settings.keyNotation == .musical && settings.maxPitchPercent == 8 && settings.assumesKeyLock == false)
        }
    }

    // MARK: - Deleting and adding again

    @Test("A delete beats an older edit from the other device, on both")
    func deleteBeatsStaleEdit() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        try mac.editor.updateTransition(id: id, at: clock.tick()) { $0.rating = 4 }
        try phone.editor.deleteTransition(id: id, at: clock.tick())
        try await phone.sync()
        try await mac.sync()
        try await settle(phone, mac)
        #expect(try phone.transition(id)?.isDeleted == true)
        #expect(try mac.transition(id)?.isDeleted == true)
        #expect(try mac.database.transitions.count() == 0)
    }

    @Test("Adding a deleted transition again, or undoing the delete, brings it back on both")
    func reAdd() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        try phone.editor.deleteTransition(id: id, at: clock.tick())
        try await settle(phone, mac)
        #expect(try mac.database.transitions.count() == 0)

        try mac.editor.addTransition(from: "am:1", to: "am:2", filling: Transition(from: "am:1", to: "am:2", notes: "Again"), at: clock.tick())
        try await settle(mac, phone)
        #expect(try phone.transition(id)?.isDeleted == false)
        #expect(try phone.transition(id)?.notes == "Again")

        let deletion = try #require(try mac.editor.deleteTransition(id: id, at: clock.tick()))
        try await settle(mac, phone)
        #expect(try phone.database.transitions.count() == 0)
        #expect(try mac.editor.undo(deletion, at: clock.tick()))
        try await settle(mac, phone)
        #expect(try phone.transition(id)?.isDeleted == false)
    }

    @Test("An edit made after a delete on a device that hadn't heard of it brings the record back")
    func laterEditWins() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        try phone.editor.deleteTransition(id: id, at: clock.tick())
        try mac.editor.updateTransition(id: id, at: clock.tick()) { $0.notes = "Still want this" }
        try await phone.sync()
        try await settle(mac, phone)
        #expect(try phone.transition(id)?.isDeleted == false)
        #expect(try phone.transition(id)?.notes == "Still want this")
    }

    @Test("Deleting songs on one device takes their transitions and slots with them on the other")
    func deleteSongs() async throws {
        let (phone, mac) = try await devices()
        _ = try await shared(phone, mac)
        let set = try phone.editor.createSetlist(name: "Friday", kind: .set, songIDs: ["am:1", "am:2"], at: clock.tick())
        try await settle(phone, mac)
        let entry = try #require(try mac.editor.deleteSongs(ids: ["am:2"], at: clock.tick()))
        try await settle(mac, phone)
        #expect(try phone.liveSongIDs() == ["am:1"])
        #expect(try phone.database.transitions.count() == 0)
        #expect(try phone.database.setlists.setlist(id: set.id)?.songIDs == ["am:1"])

        // Undo on the Mac brings all of it back on the phone.
        #expect(try mac.editor.undo(entry, at: clock.tick()))
        try await settle(mac, phone)
        #expect(try phone.liveSongIDs() == ["am:1", "am:2"])
        #expect(try phone.database.transitions.count() == 1)
        #expect(try phone.database.setlists.setlist(id: set.id)?.songIDs == ["am:1", "am:2"])
    }

    @Test("Tombstones are purged after 30 days, here, in iCloud and on the other device; younger ones stay")
    func purge() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        try phone.editor.deleteTransition(id: id, at: clock.tick())
        try await settle(phone, mac)
        clock.advance(10 * 86_400)
        try phone.editor.deleteSongs(ids: ["am:1"], at: clock.tick())
        try await settle(phone, mac)

        clock.advance(21 * 86_400)
        try await settle(phone, mac)
        let name = SyncRecordName.make(.transition, id: id)
        #expect(await cloud.record(name) == nil, "the 31-day-old tombstone left iCloud")
        #expect(try phone.transition(id) == nil && mac.transition(id) == nil)
        #expect(try phone.song("am:1")?.isDeleted == true && mac.song("am:1")?.isDeleted == true, "21 days old: kept")
        #expect(try phone.pendingCount() == 0 && mac.pendingCount() == 0)
    }

    // MARK: - The same song from two devices

    @Test("The same song added on both before syncing is one song with what each knew")
    func sameSongTwice() async throws {
        let (phone, mac) = try await devices()
        var fromMusic = catalogSong(1440, title: "Ritual", artist: "Tiësto", at: clock.now)
        fromMusic.artworkURL = "https://a/{w}x{h}.jpg"
        try phone.editor.addSongs([fromMusic], at: clock.tick())
        var fromDjay = catalogSong(1440, title: "Ritual", artist: "Tiësto", at: clock.now)
        fromDjay.refs.djayTitleID = "dj-77"
        fromDjay.bpm = ResolvedValue(value: 124, source: .djay, confidence: 1, date: clock.now)
        try mac.database.sourceImporter.importSongs([fromDjay], at: clock.tick())
        try await settle(phone, mac)
        for device in [phone, mac] {
            let song = try #require(try device.song("am:1440"))
            #expect(song.artworkURL == fromMusic.artworkURL && song.refs.djayTitleID == "dj-77" && song.bpm?.value == 124)
            #expect(try device.liveSongIDs() == ["am:1440"])
        }
    }

    @Test("A djay song under its ISRC and the Apple Music song fold into one, with its transitions")
    func foldsAcrossIDs() async throws {
        let (phone, mac) = try await devices()
        let isrc = "NLZ541900123"
        var djay = Song(id: SongID.isrc(isrc), title: "Ritual", artist: "Tiësto", isrc: isrc, addedAt: clock.now)
        djay.refs.djayTitleID = "dj-77"
        djay.bpm = ResolvedValue(value: 124, source: .djay, confidence: 1, date: clock.now)
        let other = catalogSong(2, title: "Saving Up", at: clock.now)
        try mac.database.sourceImporter.importSongs([djay, other], at: clock.tick())
        try mac.editor.addTransition(from: djay.id, to: other.id, at: clock.tick())
        try mac.editor.updateTransition(id: TransitionID.make(from: djay.id, to: other.id, kind: .transition), at: clock.tick()) {
            $0.rating = 4
        }

        try phone.editor.addSongs([catalogSong(1440, title: "Ritual", artist: "Tiësto", isrc: "nlz-541-900-123", at: clock.now)], at: clock.tick())
        try await settle(phone, mac)

        let moved = TransitionID.make(from: "am:1440", to: "am:2", kind: .transition)
        for device in [phone, mac] {
            #expect(try device.liveSongIDs() == ["am:1440", "am:2"], "\(device.name)")
            let song = try #require(try device.song("am:1440"))
            #expect(song.refs.djayTitleID == "dj-77" && song.bpm?.source == .djay, "\(device.name)")
            #expect(try device.transition(moved)?.rating == 4, "\(device.name)")
            #expect(try device.database.aliases.resolve(djay.id) == "am:1440", "\(device.name)")
        }
    }

    @Test("Two catalog songs that share an ISRC (album and single) never fold")
    func noFoldAcrossCatalogIDs() async throws {
        let (phone, mac) = try await devices()
        try phone.editor.addSongs([catalogSong(10, title: "Ritual", isrc: "NLZ541900123", at: clock.now)], at: clock.tick())
        try mac.editor.addSongs([catalogSong(11, title: "Ritual", isrc: "NLZ541900123", at: clock.now)], at: clock.tick())
        try await settle(phone, mac)
        #expect(try phone.liveSongIDs() == ["am:10", "am:11"])
        #expect(try mac.liveSongIDs() == ["am:10", "am:11"])
    }

    @Test("A re-key on one device carries the other's later edit onto the new song")
    func followsAliases() async throws {
        let (phone, mac) = try await devices()
        let placeholder = Song(id: "local:ritual", title: "ritual tiesto", artist: "", addedAt: clock.now)
        try phone.editor.addSongs([placeholder, catalogSong(2, title: "Saving Up", at: clock.now)], at: clock.tick())
        let old = try phone.editor.addTransition(from: "local:ritual", to: "am:2", at: clock.tick()).transition.id
        try await settle(phone, mac)

        try phone.database.songs.replace("local:ritual", with: catalogSong(1440, title: "Ritual", artist: "Tiësto", at: clock.now), at: clock.tick())
        try mac.editor.updateTransition(id: old, at: clock.tick()) { $0.rating = 5; $0.notes = "Drop on the one" }
        try await phone.sync()
        try await settle(mac, phone)

        let moved = TransitionID.make(from: "am:1440", to: "am:2", kind: .transition)
        for device in [phone, mac] {
            #expect(try device.liveSongIDs() == ["am:1440", "am:2"], "\(device.name)")
            #expect(try device.database.transitions.count() == 1, "\(device.name)")
            let transition = try #require(try device.transition(moved), "\(device.name)")
            #expect(transition.rating == 5 && transition.notes == "Drop on the one", "\(device.name)")
        }
    }

    // MARK: - Sets

    @Test("A set reordered on both keeps the later order and saves the other as a conflict copy")
    func setConflict() async throws {
        let (phone, mac) = try await devices()
        _ = try await shared(phone, mac)
        try phone.editor.addSongs([catalogSong(3, title: "Third", at: clock.now)], at: clock.tick())
        let set = try phone.editor.createSetlist(name: "Friday", kind: .set, songIDs: ["am:1", "am:2", "am:3"], at: clock.tick())
        try await settle(phone, mac)
        try phone.editor.moveInSetlist(id: set.id, from: 2, to: 0, at: clock.tick())
        try mac.editor.removeFromSetlist(id: set.id, itemID: set.items[0].itemID, at: clock.tick())
        try await phone.sync()
        try await settle(mac, phone)

        for device in [phone, mac] {
            let sets = try device.database.setlists.all()
            #expect(sets.count == 2, "\(device.name)")
            #expect(try device.database.setlists.setlist(id: set.id)?.songIDs == ["am:2", "am:3"], "the Mac's later order")
            let copy = try #require(sets.first { $0.id != set.id })
            #expect(copy.name == "Friday (conflict copy)" && copy.songIDs == ["am:3", "am:1", "am:2"])
        }
    }

    // MARK: - Durability and errors

    @Test("Changes made with sync off, or before a relaunch, go up when it starts")
    func durable() async throws {
        let (phone, mac) = try await devices()
        try phone.editor.addSongs([catalogSong(1, title: "Offline", at: clock.now)], at: clock.tick())
        try phone.editor.createIdea(text: "Dig into Fred again", at: clock.tick())
        // A relaunch: a new coordinator and engine on the same database, before anything was sent.
        let relaunched = try await Device.make("phone", cloud: cloud, clock: clock, database: phone.database)
        try await settle(relaunched, mac)
        #expect(try mac.liveSongIDs() == ["am:1"])
        #expect(try mac.database.ideas.all().map(\.text) == ["Dig into Fred again"])
    }

    @Test("Many records go up in several batches")
    func batches() async throws {
        let (phone, mac) = try await devices(batchSize: 7)
        let songs = (1...40).map { catalogSong($0, title: "Song \($0)", at: clock.now) }
        try phone.database.sourceImporter.importSongs(songs, at: clock.tick())
        try await settle(phone, mac)
        #expect(try mac.liveSongIDs().count == 40)
        #expect(await cloud.records.count == 40)
    }

    @Test("A lost zone is made again and the whole library goes back up")
    func zoneLost() async throws {
        let (phone, mac) = try await devices()
        _ = try await shared(phone, mac)
        await cloud.loseZone()
        try phone.editor.addSongs([catalogSong(3, title: "After the reset", at: clock.now)], at: clock.tick())
        try await settle(phone, mac)
        #expect(await cloud.zoneExists)
        #expect(await cloud.records.count == 4, "three songs and the transition")
        #expect(try mac.liveSongIDs() == ["am:1", "am:2", "am:3"])
    }

    @Test("A full iCloud keeps changes on the device until there's room")
    func quota() async throws {
        let (phone, mac) = try await devices()
        await cloud.setQuotaFull(true)
        try phone.editor.addSongs([catalogSong(1, title: "Waiting", at: clock.now)], at: clock.tick())
        try await phone.sync()
        #expect(try await phone.coordinator.status == .iCloudFull)
        #expect(try phone.pendingCount() == 1)
        #expect(await cloud.records.isEmpty)

        await cloud.setQuotaFull(false)
        try await phone.coordinator.retry()
        try await settle(phone, mac)
        #expect(try await phone.coordinator.status == .on)
        #expect(try mac.liveSongIDs() == ["am:1"])
    }

    @Test("Once there's room, the next fetch sends what a full iCloud held back, with the app still in front")
    func quotaClearedByFetch() async throws {
        let (phone, mac) = try await devices()
        await cloud.setQuotaFull(true)
        try mac.editor.addSongs([catalogSong(1, title: "Waiting", at: clock.now)], at: clock.tick())
        try await mac.sync()
        #expect(try await mac.coordinator.status == .iCloudFull)

        // Space freed from the phone; its edit goes up, and its push makes the Mac fetch. No retry().
        await cloud.setQuotaFull(false)
        try phone.editor.addSongs([catalogSong(2, title: "From the phone", at: clock.now)], at: clock.tick())
        try await phone.sync()
        try await mac.engine.fetchChanges()
        try await mac.engine.sendChanges()
        #expect(try mac.liveSongIDs() == ["am:1", "am:2"])
        #expect(try await mac.coordinator.status == .on)
        #expect(try mac.pendingCount() == 0)
        #expect(await cloud.records.count == 2)

        // Still full: a fetch tries once and comes back full, and nothing is lost.
        await cloud.setQuotaFull(true)
        try mac.editor.addSongs([catalogSong(3, title: "Later", at: clock.now)], at: clock.tick())
        try await mac.sync()
        try await mac.sync()
        #expect(try await mac.coordinator.status == .iCloudFull)
        #expect(try mac.pendingCount() == 1)
        #expect(await cloud.records.count == 2)
    }

    @Test("Keeping the library for a new account with room uploads it, even after the old one was full")
    func quotaThenNewAccount() async throws {
        let phone = try await Device.make("phone", cloud: cloud, clock: clock)
        try phone.editor.addSongs([catalogSong(1, title: "Ritual", at: clock.now)], at: clock.tick())
        await cloud.setQuotaFull(true)
        try await phone.sync()
        #expect(try await phone.coordinator.status == .iCloudFull)

        let other = FakeCloud()
        phone.engine.signIn(as: "user-2", cloud: other)
        await phone.coordinator.handle(.accountChange(.switchAccounts(previousUser: "user-1", currentUser: "user-2")))
        try await phone.coordinator.keepLocalLibrary()
        try await phone.sync()
        #expect(try await phone.coordinator.status == .on)
        #expect(await other.records.count == 1)
    }

    @Test("A record iCloud lost goes up again as new")
    func unknownItem() async throws {
        let (phone, mac) = try await devices()
        let id = try await shared(phone, mac)
        _ = await cloud.delete(SyncRecordName.make(.transition, id: id))
        // The Mac hasn't fetched the deletion, and edits: its save names a record iCloud doesn't have.
        try mac.editor.updateTransition(id: id, at: clock.tick()) { $0.rating = 3 }
        try await mac.coordinator.localChangesDidCommit()
        try await mac.engine.sendChanges()
        try await settle(mac, phone)
        #expect(try phone.transition(id)?.rating == 3)
        #expect(await cloud.record(SyncRecordName.make(.transition, id: id)) != nil)
    }

    @Test("A record this build can't read is skipped; the rest of the batch still lands")
    func unreadable() async throws {
        let (phone, mac) = try await devices()
        try phone.editor.addSongs([catalogSong(1, title: "Fine", at: clock.now), catalogSong(2, title: "Broken", at: clock.now)], at: clock.tick())
        try await phone.sync()
        var broken = try #require(await cloud.record("am:2"))
        broken.fields = ["refs": .string("not json")]
        _ = await cloud.save(broken)
        var unknown = try #require(await cloud.record("am:1"))
        unknown.recordType = "Playlist"
        unknown.recordName = "playlist:1"
        unknown.systemFields = nil
        _ = await cloud.save(unknown)
        try await mac.sync()
        #expect(try mac.liveSongIDs() == ["am:1"])
        #expect(try mac.pendingCount() == 0)
    }

    @Test("The engine's state is kept in the database; with none, sync reads as off until an account appears")
    func engineState() async throws {
        let offline = try await Device.make("ipad", cloud: cloud, clock: clock, account: nil)
        #expect(try await offline.coordinator.status == .signedOut)
        #expect(try await offline.coordinator.savedEngineState() == nil)

        let (phone, _) = try await devices()
        try await phone.sync()
        let saved = try #require(try await phone.coordinator.savedEngineState())
        #expect(String(decoding: saved, as: UTF8.self).hasPrefix("token:"))
        #expect(try await phone.coordinator.status == .on)
    }

    // MARK: - Accounts

    @Test("Signing out keeps the library; signing back in to the same account syncs it again")
    func signOut() async throws {
        let (phone, mac) = try await devices()
        _ = try await shared(phone, mac)
        await phone.coordinator.handle(.accountChange(.signOut(previousUser: "user-1")))
        #expect(try await phone.coordinator.status == .signedOut)
        #expect(try phone.liveSongIDs() == ["am:1", "am:2"])
        try phone.editor.addSongs([catalogSong(3, title: "Signed out", at: clock.now)], at: clock.tick())

        await phone.coordinator.handle(.accountChange(.signIn(currentUser: "user-1")))
        #expect(try await phone.coordinator.status == .on)
        try await settle(phone, mac)
        #expect(try mac.liveSongIDs() == ["am:1", "am:2", "am:3"])
        #expect(await cloud.records.count == 4)
    }

    @Test("Another account pauses sync until the person chooses; keeping merges the library into it")
    func switchKeep() async throws {
        let (phone, mac) = try await devices()
        _ = try await shared(phone, mac)
        let other = FakeCloud()
        phone.engine.signIn(as: "user-2", cloud: other)
        await phone.coordinator.handle(.accountChange(.switchAccounts(previousUser: "user-1", currentUser: "user-2")))
        #expect(try await phone.coordinator.status == .paused(.accountChanged(newAccountID: "user-2")))
        try await phone.sync()
        #expect(await other.records.isEmpty, "nothing goes to the new account before the choice")
        #expect(try phone.liveSongIDs() == ["am:1", "am:2"])

        try await phone.coordinator.keepLocalLibrary()
        try await phone.sync()
        #expect(try await phone.coordinator.status == .on)
        #expect(await other.records.count == 3)
        #expect(try phone.liveSongIDs() == ["am:1", "am:2"])
    }

    @Test("Removing the library after an account change takes the new account's library instead")
    func switchRemove() async throws {
        let (phone, mac) = try await devices()
        _ = try await shared(phone, mac)
        let other = FakeCloud()
        let tablet = try await Device.make("tablet", cloud: other, clock: clock, account: "user-2")
        try tablet.editor.addSongs([catalogSong(9, title: "Theirs", at: clock.now)], at: clock.tick())
        try await tablet.sync()

        phone.engine.signIn(as: "user-2", cloud: other)
        await phone.coordinator.handle(.accountChange(.switchAccounts(previousUser: "user-1", currentUser: "user-2")))
        try await phone.coordinator.removeLocalLibrary()
        try await phone.sync()
        #expect(try phone.liveSongIDs() == ["am:9"])
        #expect(await cloud.records.count == 3, "the first account's iCloud copy is untouched")
    }

    @Test("Starhop's data deleted from iCloud pauses sync and keeps the library until the person says")
    func iCloudDataDeleted() async throws {
        let (phone, mac) = try await devices()
        _ = try await shared(phone, mac)
        await cloud.loseZone()
        await phone.coordinator.handle(.zoneDeleted(.deleted))
        #expect(try await phone.coordinator.status == .paused(.iCloudDataDeleted))
        try phone.editor.addSongs([catalogSong(3, title: "Kept", at: clock.now)], at: clock.tick())
        try await phone.sync()
        #expect(await !cloud.zoneExists, "not made again behind the person's back")
        #expect(try phone.liveSongIDs() == ["am:1", "am:2", "am:3"])

        // The Mac hears of it too, and its person uploads again first, with a song of its own.
        await mac.coordinator.handle(.zoneDeleted(.deleted))
        try mac.editor.addSongs([catalogSong(4, title: "From the Mac", at: clock.now)], at: clock.tick())
        try await mac.coordinator.uploadLibraryAgain()
        try await mac.sync()
        try await phone.sync()
        #expect(try phone.liveSongIDs() == ["am:1", "am:2", "am:3"], "still paused on the phone")

        try await phone.coordinator.uploadLibraryAgain()
        try await settle(phone, mac)
        #expect(await cloud.records.count == 5)
        #expect(try phone.liveSongIDs() == ["am:1", "am:2", "am:3", "am:4"], "what the Mac uploaded during the pause")
        #expect(try mac.liveSongIDs() == ["am:1", "am:2", "am:3", "am:4"])
    }
}
