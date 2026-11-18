import Foundation
import StarhopCore
import Testing
@testable import StarhopStore

private func date(_ seconds: Double) -> Date {
    StoreFixture.date(seconds)
}

private let context = SyncMergeContext(now: { StoreFixture.date(1_000) }, conflictCopyName: { "\($0) (conflict copy)" })

private func merge<R: SyncedRecord>(local: R, server: R, base: R?) -> SyncMergeOutcome<R> {
    SyncMerge.merge(local: local, server: server, base: base, context: context)
}

private func transition(_ change: (inout Transition) -> Void = { _ in }) -> TransitionRecord {
    var transition = Transition(from: "am:1", to: "am:2", notes: "Echo out", createdAt: date(0))
    change(&transition)
    return TransitionRecord(transition)
}

@Suite("Sync: merge rules")
struct SyncMergeTests {
    @Test("A field only one side changed keeps that change, so edits to different fields both survive")
    func differentFields() {
        let base = transition()
        let local = transition { $0.technique = .echo; $0.updatedAt = date(10) }
        let server = transition { $0.bars = 16; $0.updatedAt = date(20) }
        let merged = merge(local: local, server: server, base: base).record.transition
        #expect(merged.technique == .echo, "the older side's edit survives")
        #expect(merged.bars == 16)
        #expect(merged.updatedAt == date(20))
    }

    @Test("A field both changed goes to the newer record; a tie goes to iCloud's copy")
    func newerWins() {
        let base = transition()
        let local = transition { $0.technique = .echo; $0.updatedAt = date(30) }
        let server = transition { $0.technique = .cut; $0.updatedAt = date(20) }
        #expect(merge(local: local, server: server, base: base).record.transition.technique == .echo)
        let tied = transition { $0.technique = .echo; $0.updatedAt = date(20) }
        #expect(merge(local: tied, server: server, base: base).record.transition.technique == .cut)
    }

    @Test("Ratings take the higher and status never moves back, whichever record is newer")
    func ratingAndStatus() {
        let base = transition()
        let local = transition { $0.rating = 5; $0.status = .played; $0.updatedAt = date(10) }
        let server = transition { $0.rating = 2; $0.status = .tested; $0.updatedAt = date(20) }
        let merged = merge(local: local, server: server, base: base).record.transition
        #expect(merged.rating == 5)
        #expect(merged.status == .played)
    }

    @Test("Notes keep the newer text and add the lines the older side wrote")
    func notes() {
        let base = transition { $0.notes = "Echo out\nLoop the break" }
        let local = transition { $0.notes = "Echo out\nLoop the break\nTry it at 126"; $0.updatedAt = date(10) }
        let server = transition { $0.notes = "Echo out on the 4\nLoop the break"; $0.updatedAt = date(20) }
        let merged = merge(local: local, server: server, base: base).record.transition
        #expect(merged.notes == "Echo out on the 4\nLoop the break\nTry it at 126")

        // A line the newer side deleted stays deleted.
        let trimmed = transition { $0.notes = "Loop the break"; $0.updatedAt = date(30) }
        let added = transition { $0.notes = "Echo out\nLoop the break\nNew idea"; $0.updatedAt = date(25) }
        #expect(merge(local: trimmed, server: added, base: base).record.transition.notes == "Loop the break\nNew idea")
    }

    @Test("Tags keep both sides' additions, and the newer side's removals")
    func tags() {
        var base = FullRecords.song
        base.deletedAt = nil
        base.tags = ["opener", "peak"]
        var local = base
        local.tags = ["opener", "peak", "vocal"]
        local.updatedAt = date(100)
        var server = base
        server.tags = ["opener", "closer"]
        server.updatedAt = date(200)
        let merged = merge(local: SongRecord(local), server: SongRecord(server), base: SongRecord(base)).record.song
        #expect(merged.tags == ["opener", "closer", "vocal"], "peak was removed on the newer side")
    }

    @Test("BPM, key and energy take the better source; the user's overrides follow the newer record")
    func values() {
        var base = Song(id: "am:1", title: "A", artist: "X", addedAt: date(0))
        base.bpm = ResolvedValue(value: 120, source: .previewEstimate, confidence: 0.3, date: date(0))
        var local = base
        local.bpm = ResolvedValue(value: 124, source: .djay, confidence: 0.9, date: date(5))
        local.bpmOverride = 125
        local.updatedAt = date(10)
        var server = base
        server.bpm = ResolvedValue(value: 121, source: .fullTrackAnalysis, confidence: 0.8, date: date(6))
        server.bpmOverride = 126
        server.updatedAt = date(20)
        let merged = merge(local: SongRecord(local), server: SongRecord(server), base: SongRecord(base)).record.song
        #expect(merged.bpm?.source == .djay, "tier 1 beats tier 2, though the server's record is newer")
        #expect(merged.bpmOverride == 126)
    }

    @Test("A delete beats an older edit; an edit or a re-add after the delete brings the record back")
    func deleteAgainstEdit() {
        let base = transition()
        let deleted = transition { $0.deletedAt = date(50); $0.updatedAt = date(50) }
        let staleEdit = transition { $0.rating = 3; $0.updatedAt = date(40) }
        #expect(merge(local: staleEdit, server: deleted, base: base).record == deleted)
        #expect(merge(local: deleted, server: staleEdit, base: base).record == deleted, "either way round")

        let laterEdit = transition { $0.rating = 3; $0.updatedAt = date(60) }
        let back = merge(local: laterEdit, server: deleted, base: base).record.transition
        #expect(back.deletedAt == nil && back.rating == 3)

        let tie = transition { $0.rating = 3; $0.updatedAt = date(50) }
        #expect(merge(local: tie, server: deleted, base: base).record == deleted, "a tie goes to the delete")
    }

    @Test("The same song added on two devices: whatever either knows is kept")
    func sameSongTwice() {
        var phone = Song(id: "am:1440", title: "Ritual", artist: "Tiësto", appleMusicId: "1440", addedAt: date(10))
        phone.artworkURL = "https://a/{w}x{h}.jpg"
        phone.tags = ["opener"]
        phone.updatedAt = date(10)
        var mac = Song(id: "am:1440", title: "Ritual", artist: "Tiësto", appleMusicId: "1440", addedAt: date(5))
        mac.refs.djayTitleID = "dj1"
        mac.bpm = ResolvedValue(value: 124, source: .djay, confidence: 1, date: date(5))
        mac.tags = ["peak"]
        mac.notes = "From djay"
        mac.updatedAt = date(5)
        let merged = merge(local: SongRecord(phone), server: SongRecord(mac), base: nil).record.song
        #expect(merged.artworkURL == phone.artworkURL)
        #expect(merged.refs.djayTitleID == "dj1")
        #expect(merged.bpm?.value == 124)
        #expect(merged.tags == ["opener", "peak"])
        #expect(merged.notes == "From djay")
        #expect(merged.addedAt == date(5), "the earlier add")
        #expect(merged.updatedAt == date(10))
    }

    @Test("A set whose order both sides changed keeps the newer order and saves the older as a copy")
    func setConflictCopy() throws {
        let items = [SetItem(itemID: "a", songID: "am:1"), SetItem(itemID: "b", songID: "am:2")]
        let base = SetlistRecord(Setlist(id: "set-1", name: "Friday", items: items, createdAt: date(0)))
        var local = base
        local.setlist.items = items + [SetItem(itemID: "c", songID: "am:3")]
        local.setlist.updatedAt = date(10)
        var server = base
        server.setlist.items = Array(items.reversed())
        server.setlist.notes = "Warm room"
        server.setlist.updatedAt = date(20)
        let outcome = merge(local: local, server: server, base: base)
        #expect(outcome.record.setlist.items == server.setlist.items)
        #expect(outcome.record.setlist.notes == "Warm room")
        let copy = try #require(outcome.copies.first?.setlist)
        #expect(outcome.copies.count == 1)
        #expect(copy.name == "Friday (conflict copy)")
        #expect(copy.items.map(\.songID) == ["am:1", "am:2", "am:3"])
        #expect(copy.id != "set-1")
        #expect(merge(local: local, server: server, base: base).copies.first?.setlist.id == copy.id, "the same conflict, the same copy")

        // Only one side changed the order: no copy.
        var renamed = base
        renamed.setlist.name = "Saturday"
        renamed.setlist.updatedAt = date(30)
        let one = merge(local: renamed, server: server, base: base)
        #expect(one.copies.isEmpty)
        #expect(one.record.setlist.name == "Saturday" && one.record.setlist.items == server.setlist.items)
    }

    @Test("Settings merge field by field; a fresh device's defaults never beat a change")
    func settings() {
        let defaults = SettingsRecord(SyncedSettings(), updatedAt: date(0))
        let phone = SettingsRecord(SyncedSettings(keyNotation: .openKey), updatedAt: date(10))
        let mac = SettingsRecord(SyncedSettings(maxPitchPercent: 8), updatedAt: date(20))
        let merged = merge(local: phone, server: mac, base: defaults).record.settings
        #expect(merged.keyNotation == .openKey && merged.maxPitchPercent == 8)
        #expect(merge(local: SettingsRecord.blank(id: "settings"), server: mac, base: nil).record.settings.maxPitchPercent == 8)
    }

    @Test("Merging is settled: the same changes merged into the result again change nothing")
    func idempotent() {
        let base = transition()
        let local = transition { $0.technique = .echo; $0.rating = 2; $0.updatedAt = date(10) }
        let server = transition { $0.bars = 16; $0.rating = 4; $0.notes = "Echo out\nOn the 4"; $0.updatedAt = date(20) }
        let merged = merge(local: local, server: server, base: base).record
        // The device's changes against the merged copy, as when its save conflicted twice.
        #expect(merge(local: local, server: merged, base: base).record == merged)
        #expect(merge(local: merged, server: merged, base: server).record == merged)
    }
}
