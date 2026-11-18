import Foundation
import StarhopCore

/// What a merge needs from outside the data: the time, and how to name a set's conflict copy. Packages
/// return values, not words, so the app passes the name in from its string catalog.
public struct SyncMergeContext: Sendable {
    public var now: @Sendable () -> Date
    /// The name for the copy a set conflict leaves, given the set's name ("Friday (conflict copy)").
    public var conflictCopyName: @Sendable (String) -> String

    public init(now: @escaping @Sendable () -> Date = { Date() }, conflictCopyName: @escaping @Sendable (String) -> String) {
        self.now = now
        self.conflictCopyName = conflictCopyName
    }
}

/// A merge's result: the record to keep, and any new records it made (a set's conflict copy).
struct SyncMergeOutcome<Record: SyncedRecord> {
    var record: Record
    var copies: [Record] = []
}

/// How two copies of one record become one: this device's (`local`) and iCloud's (`server`), when both
/// changed since this device last synced (`base`, the server's copy as this device last saw it).
///
/// The rules, in order:
///
/// 1. **Field by field, against the base.** A field only one side changed takes that side's value, so an
///    edit on the phone and a different edit on the Mac both survive. Only a field both sides changed, to
///    different values, is a real conflict, and its rule below decides. When this device has never synced
///    the record (the same song added on both devices, or a library imported on both before sync was on),
///    the base is a blank record, so whatever either side knows is kept and only two different values
///    conflict.
/// 2. **A conflict goes to the newer record** (the later `updatedAt`; a tie goes to iCloud's copy, which
///    other devices may already have), except:
///    - Ratings take the higher, as data-model.md says.
///    - A transition's status takes the further one (idea, heard, tested, played): it never moves back.
///    - Tags keep both sides' additions; a tag the newer side removed stays removed.
///    - Notes keep the newer text, and then add each line the older side wrote that the newer text doesn't
///      have. data-model.md says to save the other text into a notes history; there's no history yet, so
///      the lines go in the notes themselves, where Nick will see them, rather than nowhere.
///    - BPM, key and energy (the resolved values) take the better source on the ladder (bpm-key.md), the
///      newer record on a tie. The user's own overrides follow the newer record.
///    - A set's running order is one field, so it can't scramble: the newer order wins, and the older
///      version is saved beside it as a new set named by `SyncMergeContext.conflictCopyName`.
///    - `addedAt` and `createdAt` keep the earlier date.
/// 3. **A delete against an edit: the later one wins**, by when each happened: the tombstone's `deletedAt`
///    against the live copy's `updatedAt`, a tie to the delete. So an edit older than the delete (stale)
///    can't bring a record back, but restoring it or adding it again afterwards does. The winning tombstone
///    is kept as it is. Tombstones are purged after 30 days (`SyncStore.purgeTombstones`), and this is the
///    window in which they win: an edit made on a device that was offline for longer comes back as new.
/// 4. The result's `updatedAt` is the later of the two.
enum SyncMerge {
    static func merge<Record: SyncedRecord>(
        local: Record, server: Record, base: Record?, context: SyncMergeContext
    ) -> SyncMergeOutcome<Record> {
        let base = base ?? Record.blank(id: server.syncID)
        let localIsNewer = local.syncUpdatedAt > server.syncUpdatedAt

        switch (local.syncDeletedAt, server.syncDeletedAt) {
        case let (deleted?, nil) where server.syncUpdatedAt <= deleted:
            return SyncMergeOutcome(record: local)
        case let (nil, deleted?) where local.syncUpdatedAt <= deleted:
            return SyncMergeOutcome(record: server)
        default:
            break
        }

        var record = server
        for field in mergeFields(Record.self) {
            field.merge(local, server, base, localIsNewer, &record)
        }
        record.syncUpdatedAt = max(local.syncUpdatedAt, server.syncUpdatedAt)
        if local.syncDeletedAt == nil || server.syncDeletedAt == nil {
            // Both live, or one side brought it back after the other deleted it.
            record.syncDeletedAt = nil
        }
        var outcome = SyncMergeOutcome(record: record)
        if let copy = conflictCopy(local: local, server: server, base: base, merged: record, localIsNewer: localIsNewer, context: context) {
            outcome.copies.append(copy)
        }
        return outcome
    }

    /// The fields each type merges, and how a conflict in each is settled. IDs, a transition's ends and
    /// kind, the tombstone and `updatedAt` aren't here: `merge` handles those.
    static func mergeFields<Record: SyncedRecord>(_ type: Record.Type) -> [MergeField<Record>] {
        switch type {
        case is SongRecord.Type: songFields as! [MergeField<Record>]
        case is TransitionRecord.Type: transitionFields as! [MergeField<Record>]
        case is SetlistRecord.Type: setlistFields as! [MergeField<Record>]
        case is IdeaRecord.Type: ideaFields as! [MergeField<Record>]
        case is SettingsRecord.Type: settingsFields as! [MergeField<Record>]
        case is AliasRecord.Type: aliasFields as! [MergeField<Record>]
        default: []
        }
    }

    static var songFields: [MergeField<SongRecord>] { [
        .newer(\.song.title), .newer(\.song.artist), .newer(\.song.album),
        // A length and its source travel together.
        .newer(\.durationPair),
        .newer(\.song.isrc), .newer(\.song.appleMusicId), .newer(\.song.artworkURL), .newer(\.song.previewURL),
        .newer(\.song.url), .newer(\.song.genres), .newer(\.song.releaseDate), .newer(\.song.explicit),
        .newer(\.song.refs.spotifyURI), .newer(\.song.refs.soundcloudURL), .newer(\.song.refs.rekordboxTrackID),
        .newer(\.song.refs.djayTitleID), .newer(\.song.refs.fileFingerprint),
        .betterSource(\.song.bpm), .betterSource(\.song.key), .betterSource(\.song.energy),
        .newer(\.song.bpmOverride), .newer(\.song.keyOverride), .newer(\.song.energyOverride),
        .higher(\.song.rating), .lines(\.song.notes), .tags(\.song.tags),
        .newer(\.song.cues.mixIn), .newer(\.song.cues.mixOut), .newer(\.song.origin),
        .earlier(\.song.addedAt),
    ] }

    static var transitionFields: [MergeField<TransitionRecord>] { [
        .higher(\.transition.rating), .newer(\.transition.technique), .newer(\.transition.bars),
        .newer(\.transition.outAt), .newer(\.transition.inAt), .lines(\.transition.notes),
        .newer(\.transition.fromKey), .newer(\.transition.toKey), .higher(\.transition.status),
        .newer(\.transition.source), .newer(\.transition.starred), .earlier(\.transition.createdAt),
    ] }

    static var setlistFields: [MergeField<SetlistRecord>] { [
        .newer(\.setlist.kind), .newer(\.setlist.name), .lines(\.setlist.notes), .newer(\.setlist.venue),
        .newer(\.setlist.date), .newer(\.setlist.items), .newer(\.setlist.energyShape),
        .newer(\.setlist.targetMinutes), .earlier(\.setlist.createdAt),
    ] }

    static var ideaFields: [MergeField<IdeaRecord>] { [
        .newer(\.idea.text), .newer(\.idea.kind), .newer(\.idea.source), .earlier(\.idea.createdAt),
    ] }

    static var settingsFields: [MergeField<SettingsRecord>] { [
        .newer(\.settings.keyNotation), .newer(\.settings.tempoFoldRange), .newer(\.settings.maxPitchPercent),
        .newer(\.settings.assumesKeyLock), .newer(\.settings.learnedMixCheckWeights),
        .newer(\.settings.allowsPreviewEstimates),
    ] }

    static var aliasFields: [MergeField<AliasRecord>] { [
        .newer(\.alias.newID), .earlier(\.alias.createdAt),
    ] }

    // MARK: - Set conflict copies

    /// A set whose running order both sides changed, differently: the newer order is in the merge, and
    /// the older side's whole set comes back as a new one, named by the context. Its ID is derived from the
    /// set and the losing version, so merging the same conflict twice makes one copy.
    static func conflictCopy<Record: SyncedRecord>(
        local: Record, server: Record, base: Record, merged: Record, localIsNewer: Bool, context: SyncMergeContext
    ) -> Record? {
        guard let local = local as? SetlistRecord, let server = server as? SetlistRecord, let base = base as? SetlistRecord,
              let merged = merged as? SetlistRecord, merged.setlist.deletedAt == nil
        else { return nil }
        let (l, s, b) = (local.setlist.items, server.setlist.items, base.setlist.items)
        guard l != s, l != b, s != b else { return nil }
        let older = localIsNewer ? server.setlist : local.setlist
        guard !older.items.isEmpty else { return nil }
        let itemIDs = older.items.map(\.itemID).joined(separator: ",")
        let seed = "\(older.id)|\(EpochMilliseconds.milliseconds(older.updatedAt))|\(itemIDs)"
        let now = EpochMilliseconds.normalized(context.now())
        let copy = Setlist(
            id: uuidString(fromHashOf: seed), kind: older.kind, name: context.conflictCopyName(older.name),
            notes: older.notes, venue: older.venue, date: older.date,
            items: older.items.map { SetItem(itemID: uuidString(fromHashOf: seed + "|" + $0.itemID), songID: $0.songID, note: $0.note) },
            energyShape: older.energyShape, targetMinutes: older.targetMinutes, createdAt: now, updatedAt: now
        )
        return SetlistRecord(copy) as? Record
    }

    /// A UUID-shaped string from the first 16 bytes of `text`'s SHA-256: the same text, the same ID, on
    /// every device.
    static func uuidString(fromHashOf text: String) -> String {
        let hex = SHA256.hexDigest(text).uppercased()
        let chars = Array(hex.prefix(32))
        let groups = [0..<8, 8..<12, 12..<16, 16..<20, 20..<32].map { String(chars[$0]) }
        return groups.joined(separator: "-")
    }
}

// MARK: - Fields

/// One field of a record and how a merge settles it.
struct MergeField<Root> {
    let merge: (_ local: Root, _ server: Root, _ base: Root, _ localIsNewer: Bool, _ result: inout Root) -> Void

    /// Three-way: a field only one side changed from the base takes that side's value; a field both changed
    /// to different values goes to `conflict(local, server, base, localIsNewer)`.
    static func threeWay<Value: Equatable>(
        _ keyPath: WritableKeyPath<Root, Value>,
        conflict: @escaping (_ local: Value, _ server: Value, _ base: Value, _ localIsNewer: Bool) -> Value
    ) -> MergeField {
        MergeField { local, server, base, localIsNewer, result in
            let l = local[keyPath: keyPath], s = server[keyPath: keyPath], b = base[keyPath: keyPath]
            if l == s || l == b {
                result[keyPath: keyPath] = s
            } else if s == b {
                result[keyPath: keyPath] = l
            } else {
                result[keyPath: keyPath] = conflict(l, s, b, localIsNewer)
            }
        }
    }

    /// A conflict goes to the newer record.
    static func newer<Value: Equatable>(_ keyPath: WritableKeyPath<Root, Value>) -> MergeField {
        threeWay(keyPath) { local, server, _, localIsNewer in localIsNewer ? local : server }
    }

    /// A conflict takes the higher value.
    static func higher<Value: Comparable>(_ keyPath: WritableKeyPath<Root, Value>) -> MergeField {
        threeWay(keyPath) { local, server, _, _ in max(local, server) }
    }

    /// A conflict takes the higher value; no value counts as the lowest.
    static func higher<Value: Comparable>(_ keyPath: WritableKeyPath<Root, Value?>) -> MergeField {
        threeWay(keyPath) { local, server, _, _ in
            switch (local, server) {
            case let (l?, s?): max(l, s)
            default: local ?? server
            }
        }
    }

    /// Always the earlier date, whatever the base says: when a record was first made.
    static func earlier(_ keyPath: WritableKeyPath<Root, Date>) -> MergeField {
        MergeField { local, server, _, _, result in
            result[keyPath: keyPath] = min(local[keyPath: keyPath], server[keyPath: keyPath])
        }
    }

    /// Tags: the newer side's tags, in its order, then each tag the older side added since the base.
    static func tags(_ keyPath: WritableKeyPath<Root, [String]>) -> MergeField {
        threeWay(keyPath) { local, server, base, localIsNewer in
            let (newer, older) = localIsNewer ? (local, server) : (server, local)
            var seen = Set(newer)
            let before = Set(base)
            return newer + older.filter { !before.contains($0) && seen.insert($0).inserted }
        }
    }

    /// Notes: the newer text, then each line the older side wrote that's neither in the base nor in the
    /// newer text, in the older side's order.
    static func lines(_ keyPath: WritableKeyPath<Root, String>) -> MergeField {
        threeWay(keyPath) { local, server, base, localIsNewer in
            let (newer, older) = localIsNewer ? (local, server) : (server, local)
            return SyncTextMerge.merge(newer: newer, older: older, base: base)
        }
    }

    /// A resolved BPM, key or energy: the better source on the ladder; the newer record on a tie.
    static func betterSource<Value: Hashable & Sendable & Codable>(
        _ keyPath: WritableKeyPath<Root, ResolvedValue<Value>?>
    ) -> MergeField {
        threeWay(keyPath) { local, server, _, localIsNewer in
            guard let l = local, let s = server else { return local ?? server }
            if l.source.tier != s.source.tier { return l.source.tier < s.source.tier ? l : s }
            return localIsNewer ? l : s
        }
    }
}

enum SyncTextMerge {
    /// `newer`, then the lines of `older` that are new since `base` and missing from `newer`.
    static func merge(newer: String, older: String, base: String) -> String {
        let have = Set(lines(newer))
        let before = Set(lines(base))
        var seen: Set<String> = []
        let added = lines(older).filter { line in
            !line.trimmingCharacters(in: .whitespaces).isEmpty && !have.contains(line) && !before.contains(line)
                && seen.insert(line).inserted
        }
        guard !added.isEmpty else { return newer }
        guard !newer.isEmpty else { return added.joined(separator: "\n") }
        let separator = newer.hasSuffix("\n") ? "" : "\n"
        return newer + separator + added.joined(separator: "\n")
    }

    private static func lines(_ text: String) -> [String] {
        text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }
}

/// A song's length and where it came from, merged as one field so a length never ends up with another
/// length's source.
struct DurationPair: Equatable {
    var durationMs: Int?
    var durationSource: DurationSource?
}

extension SongRecord {
    var durationPair: DurationPair {
        get { DurationPair(durationMs: song.durationMs, durationSource: song.durationSource) }
        set {
            song.durationMs = newValue.durationMs
            song.durationSource = newValue.durationMs == nil ? nil : newValue.durationSource
        }
    }
}
