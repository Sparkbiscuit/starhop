import CloudKit
import Foundation
import GRDB
import StarhopCore
import Testing
@testable import StarhopStore

private func date(_ seconds: Double) -> Date {
    StoreFixture.date(seconds)
}

/// One of each type with every field set to something other than its default.
enum FullRecords {
    static let key = MusicalKey(tonic: 6, mode: .major)

    static var song: Song {
        Song(
            id: "am:1440", title: "Ritual", artist: "Tiësto", album: "Ritual (Single)", durationMs: 201_000,
            durationSource: .appleMusic, isrc: "NLZ541900123", appleMusicId: "1440", artworkURL: "https://a/{w}x{h}.jpg",
            previewURL: "https://p.m4a", url: "https://music.apple.com/1440", genres: ["Dance", "House"],
            releaseDate: date(-86_400), explicit: true,
            refs: SongRefs(spotifyURI: "spotify:1", soundcloudURL: "https://sc", rekordboxTrackID: "rb1", djayTitleID: "dj1", fileFingerprint: "f1"),
            bpm: ResolvedValue(value: 124.5, source: .djay, confidence: 0.9, candidates: [124.5, 62.25], date: date(1)),
            key: ResolvedValue(value: key, source: .rekordbox, confidence: 0.7, candidates: [key], date: date(2)),
            energy: ResolvedValue(value: 7, source: .previewEstimate, confidence: 0.4, candidates: [7], date: date(3)),
            bpmOverride: 126, keyOverride: MusicalKey(tonic: 2, mode: .minor), energyOverride: 8, rating: 4,
            notes: "Big intro\nDrop at 1:04", tags: ["opener", "peak"], cues: SongCues(mixIn: 16, mixOut: 180.5),
            origin: SongOrigin(kind: .notes, label: "Note 1", raw: "ritual tiesto", confidence: .check),
            addedAt: date(10), updatedAt: date(20), deletedAt: date(30)
        )
    }

    static var transition: Transition {
        Transition(
            from: "am:1440", to: "am:999", kind: .transition, rating: 5, technique: .echo, bars: 16, outAt: 170.5,
            inAt: 4, notes: "Echo out", fromKey: key, toKey: MusicalKey(tonic: 9, mode: .minor), status: .tested,
            source: .djayHistory, starred: true, createdAt: date(11), updatedAt: date(21), deletedAt: date(31)
        )
    }

    static var setlist: Setlist {
        Setlist(
            id: "6F1C2A9E-0000-4000-8000-000000000001", kind: .chain, name: "Friday", notes: "Warm room", venue: "Wayside",
            date: date(500), items: [SetItem(itemID: "i1", songID: "am:1440", note: "Ride it"), SetItem(itemID: "i2", songID: "am:999")],
            energyShape: [3, 5, 8], targetMinutes: 60, createdAt: date(12), updatedAt: date(22), deletedAt: date(32)
        )
    }

    static var idea: IdeaRecord {
        IdeaRecord(Idea(id: "idea:1", text: "Dig into Ritual remixes", kind: .artist, source: "Note 2", createdAt: date(13)),
                   updatedAt: date(23), deletedAt: date(33))
    }

    static var settings: SettingsRecord {
        SettingsRecord(SyncedSettings(keyNotation: .openKey, tempoFoldRange: 80..<160, maxPitchPercent: 8, assumesKeyLock: false,
                                      learnedMixCheckWeights: ["key": 0.4], allowsPreviewEstimates: false), updatedAt: date(24))
    }

    static var alias: AliasRecord {
        AliasRecord(SongAlias(oldID: "local:abc", newID: "am:1440", createdAt: date(14)), updatedAt: date(25), deletedAt: date(35))
    }
}

@Suite("Sync: record names and fields")
struct SyncMappingTests {
    @Test("Songs and transitions are named by their IDs; other types get a prefix")
    func names() {
        #expect(SyncRecordName.make(.song, id: "am:1440") == "am:1440")
        #expect(SyncRecordName.make(.song, id: "isrc:NLZ541900123") == "isrc:NLZ541900123")
        #expect(SyncRecordName.make(.song, id: "local:6F1C2A9E-0000-4000-8000-000000000001") == "local:6F1C2A9E-0000-4000-8000-000000000001")
        let transition = TransitionID.make(from: "am:1", to: "am:2", kind: .transition)
        #expect(SyncRecordName.make(.transition, id: transition) == transition)
        #expect(SyncRecordName.make(.setlist, id: "6F1C2A9E-0000") == "set:6F1C2A9E-0000")
        #expect(SyncRecordName.make(.idea, id: "idea:1") == "idea:idea:1")
        #expect(SyncRecordName.make(.alias, id: "am:1") == "alias:am:1")
        #expect(SyncRecordName.make(.settings, id: "settings") == "settings")
    }

    @Test("An ID CloudKit can't take, or one that looks like another type, is escaped or hashed")
    func unsafeNames() {
        #expect(SyncRecordName.make(.song, id: "_private") == "song:%5Fprivate")
        #expect(SyncRecordName.make(.song, id: "local:Tiësto mix") == "song:local:Ti%C3%ABsto%20mix")
        #expect(SyncRecordName.make(.song, id: "tr:abc") == "song:tr:abc")
        #expect(SyncRecordName.make(.song, id: "set:1") == "song:set:1")
        #expect(SyncRecordName.make(.transition, id: "ln:notes0") == "transition:ln:notes0")
        let long = String(repeating: "x", count: 300)
        let hashed = SyncRecordName.make(.song, id: "local:" + long)
        #expect(hashed.hasPrefix("hash:song:") && hashed.utf8.count <= 255)
        #expect(hashed == SyncRecordName.make(.song, id: "local:" + long), "the same ID, the same name")
        // The same ID in every type gives a different name for each.
        let names = SyncRecordType.allCases.map { SyncRecordName.make($0, id: "am:1") }
        #expect(Set(names).count == names.count)
    }

    @Test("Every column of every synced table is a field, named as the column", arguments: SyncRecordType.allCases)
    func fieldsAreColumns(_ type: SyncRecordType) throws {
        let database = try StarhopDatabase.inMemory()
        let columns = try database.reader.read { db in try db.columns(in: type.table).map(\.name) }
        let record: any SyncedRecord = switch type {
        case .song: SongRecord(FullRecords.song)
        case .transition: TransitionRecord(FullRecords.transition)
        case .setlist: SetlistRecord(FullRecords.setlist)
        case .idea: FullRecords.idea
        case .settings: FullRecords.settings
        case .alias: FullRecords.alias
        }
        #expect(Set(try record.syncFields().keys) == Set(columns))
        #expect(try record.syncFields()["v"] == .int(Int64(StarhopSchema.recordVersion)))
    }

    @Test("Each type comes back from its fields exactly, every field set")
    func roundTrip() throws {
        let database = try StarhopDatabase.inMemory()
        try database.reader.read { db in
            func check<R: SyncedRecord>(_ record: R) throws {
                let back = try R.decode(try record.syncFields(), id: record.syncID, db)
                #expect(back == record, "\(R.syncType)")
            }
            try check(SongRecord(FullRecords.song))
            try check(TransitionRecord(FullRecords.transition))
            try check(SetlistRecord(FullRecords.setlist))
            try check(FullRecords.idea)
            try check(FullRecords.settings)
            try check(FullRecords.alias)
        }
    }

    @Test("A record from an older build reads with defaults; a field from a newer build is ignored")
    func addOnly() throws {
        let database = try StarhopDatabase.inMemory()
        try database.reader.read { db in
            var fields = try TransitionRecord(FullRecords.transition).syncFields()
            fields["fromKey"] = nil
            fields["toKey"] = nil
            fields["starred"] = nil
            fields["futureField"] = .string("from build 900")
            let transition = try TransitionRecord.decode(fields, id: FullRecords.transition.id, db).transition
            #expect(transition.fromKey == nil && transition.toKey == nil)
            #expect(transition.starred == false, "the column's default")
            #expect(transition.rating == 5)

            var song = try SongRecord(FullRecords.song).syncFields()
            song["durationSource"] = nil
            song["id"] = nil
            let decoded = try SongRecord.decode(song, id: "am:1440", db).song
            #expect(decoded.id == "am:1440", "the ID from the record name when the fields lack it")
            #expect(decoded.durationSource == nil && decoded.durationMs == 201_000)

            song["title"] = nil
            #expect(throws: SyncMappingError.missingField(type: .song, field: "title")) {
                try SongRecord.decode(song, id: "am:1440", db)
            }
        }
    }

    @Test("Field values keep their CloudKit types through a CKRecord: integers, doubles, strings, bytes")
    func cloudKitRecord() throws {
        let zone = CKRecordZone.ID(zoneName: CloudSyncEngine.zoneName, ownerName: CKCurrentUserDefaultName)
        let fields: SyncFields = [
            "title": .string("Ritual"), "explicit": .int(1), "addedAt": .int(1_794_774_120_000), "bpmOverride": .double(126),
            "outAt": .double(170.5), "blob": .bytes(Data([1, 2, 3])),
        ]
        let record = SyncRecord(recordType: "Song", recordName: "am:1440", fields: fields).makeCKRecord(zoneID: zone)
        #expect(record.recordType == "Song" && record.recordID.recordName == "am:1440" && record.recordID.zoneID == zone)
        let back = SyncRecord(record)
        #expect(back.fields == fields)
        #expect(back.systemFields != nil)

        // A null clears the field on the record it's set on.
        let cleared = SyncRecord(recordType: "Song", recordName: "am:1440", fields: ["bpmOverride": .null], systemFields: back.systemFields)
            .makeCKRecord(zoneID: zone)
        #expect(cleared["bpmOverride"] == nil)
        #expect(cleared.changedKeys() == ["bpmOverride"], "only the fields set count as changed, so only they are sent")
    }

    @Test("Every field of every type goes through a CKRecord and back unchanged: no name CloudKit reserves")
    func everyFieldThroughCloudKit() throws {
        let zone = CKRecordZone.ID(zoneName: CloudSyncEngine.zoneName, ownerName: CKCurrentUserDefaultName)
        let records: [any SyncedRecord] = [
            SongRecord(FullRecords.song), TransitionRecord(FullRecords.transition), SetlistRecord(FullRecords.setlist),
            FullRecords.idea, FullRecords.settings, FullRecords.alias,
        ]
        for record in records {
            let type = type(of: record).syncType
            let fields = try record.syncFields().filter { $0.value != .null }
            let name = SyncRecordName.make(type, id: record.syncID)
            let ckRecord = SyncRecord(recordType: type.rawValue, recordName: name, fields: fields).makeCKRecord(zoneID: zone)
            #expect(Set(ckRecord.allKeys()) == Set(fields.keys), "\(type)")
            #expect(SyncRecord(ckRecord).fields == fields, "\(type)")
        }
    }

    @Test("System fields archive and come back on the record they belong to")
    func systemFields() throws {
        let zone = CKRecordZone.ID(zoneName: CloudSyncEngine.zoneName, ownerName: CKCurrentUserDefaultName)
        let original = CKRecord(recordType: "Transition", recordID: CKRecord.ID(recordName: "tr:0011223344556677", zoneID: zone))
        let archived = SyncRecord.archiveSystemFields(of: original)
        let restored = try #require(SyncRecord.unarchiveSystemFields(archived))
        #expect(restored.recordID == original.recordID && restored.recordType == "Transition")
        #expect(restored.allKeys().isEmpty, "system fields only")
        // System fields for another record are ignored rather than saved under the wrong name.
        let other = SyncRecord(recordType: "Transition", recordName: "tr:ffff", fields: [:], systemFields: archived).makeCKRecord(zoneID: zone)
        #expect(other.recordID.recordName == "tr:ffff")
    }

    @Test("CloudKit errors map to what the coordinator does about them")
    func errors() {
        #expect(CloudSyncEngine.failure(CKError(.zoneNotFound)) == .zoneNotFound)
        #expect(CloudSyncEngine.failure(CKError(.userDeletedZone)) == .zoneDeletedByPerson)
        #expect(CloudSyncEngine.failure(CKError(.unknownItem)) == .unknownItem)
        #expect(CloudSyncEngine.failure(CKError(.quotaExceeded)) == .quotaExceeded)
        #expect(CloudSyncEngine.failure(CKError(.networkUnavailable)) == .retryable)
        #expect(CloudSyncEngine.failure(CKError(.requestRateLimited)) == .retryable)
        #expect(CloudSyncEngine.failure(CKError(.serverRecordChanged)) == .serverRecordChanged(nil))
        #expect(CloudSyncEngine.failure(CKError(.permissionFailure)) == .other(CKError.Code.permissionFailure.rawValue))
    }

    @Test("Going up, a record carries only the fields that changed since the server's copy")
    func changedFieldsOnly() throws {
        let database = try StarhopDatabase.inMemory()
        let store = database.sync
        var song = FullRecords.song
        song.deletedAt = nil
        try database.songs.save(song)
        let name = "am:1440"
        _ = try store.pending()
        let first = try #require(try store.outgoing(recordName: name))
        #expect(first.record.systemFields == nil)
        #expect(first.record.fields["bpmOverride"] == .double(126))
        #expect(first.record.fields["deletedAt"] == nil, "a new record leaves empty fields out")
        try store.didSave(recordName: name, systemFields: Data("tag1".utf8), sent: (first.seq, first.fields))
        #expect(try store.pendingCount() == 0)

        try database.editor.editSong(id: "am:1440", at: date(40)) { $0.bpmOverride = nil }
        _ = try store.pending()
        let second = try #require(try store.outgoing(recordName: name))
        #expect(second.record.systemFields == Data("tag1".utf8))
        #expect(Set(second.record.fields.keys) == ["bpmOverride", "updatedAt"])
        #expect(second.record.fields["bpmOverride"] == .null)
    }
}
