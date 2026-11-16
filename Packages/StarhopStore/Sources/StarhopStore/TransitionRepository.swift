import Foundation
import GRDB
import StarhopCore

/// Transitions: reads, writes and observable requests. Every read skips tombstoned transitions.
///
/// A mashup has no direction, so like the web's graph (`web/src/lib/graph.ts`) it shows on both sides of
/// a song: in what the song mixes into and in what it comes from. Lists for one song are ordered as the web
/// orders them: highest rating, then starred, then oldest first.
public struct TransitionRepository: Sendable {
    let writer: any DatabaseWriter

    init(_ writer: any DatabaseWriter) {
        self.writer = writer
    }

    static let from = Column("from")
    static let to = Column("to")
    static let kind = Column("kind")
    static let mashup = TransitionKind.mashup.rawValue

    // MARK: Requests

    /// Every live transition, oldest first.
    public static func all(_ db: Database) throws -> [Transition] {
        try live.order(Column("createdAt"), StoreColumn.id).fetchAll(db).map(\.transition)
    }

    /// What the song mixes into: transitions out of it, and mashups with it on either side.
    public static func from(_ db: Database, songID: String) throws -> [Transition] {
        try live
            .filter(from == songID || (kind == mashup && to == songID))
            .order(songOrder)
            .fetchAll(db).map(\.transition)
    }

    /// What the song comes from: transitions into it, and mashups with it on either side.
    public static func to(_ db: Database, songID: String) throws -> [Transition] {
        try live
            .filter(to == songID || (kind == mashup && from == songID))
            .order(songOrder)
            .fetchAll(db).map(\.transition)
    }

    public static func transition(_ db: Database, id: String) throws -> Transition? {
        try live.filter(key: id).fetchOne(db)?.transition
    }

    public static func count(_ db: Database) throws -> Int {
        try live.fetchCount(db)
    }

    static var live: QueryInterfaceRequest<TransitionRecord> {
        TransitionRecord.filter(StoreColumn.deletedAt == nil)
    }

    static var songOrder: [any SQLOrderingTerm] {
        [Column("rating").desc, Column("starred").desc, Column("createdAt"), StoreColumn.id]
    }

    /// Live transitions with any of `songIDs` on either end.
    static func touching(_ db: Database, songIDs: [String]) throws -> [Transition] {
        try live.filter(songIDs.contains(from) || songIDs.contains(to)).fetchAll(db).map(\.transition)
    }

    /// The row with `id`, tombstoned or not.
    static func row(_ db: Database, id: String) throws -> Transition? {
        try TransitionRecord.fetchOne(db, key: id)?.transition
    }

    // MARK: Observations

    public func observeAll() -> ValueObservation<ValueReducers.Fetch<[Transition]>> {
        ValueObservation.tracking(Self.all)
    }

    public func observeFrom(songID: String) -> ValueObservation<ValueReducers.Fetch<[Transition]>> {
        ValueObservation.tracking { db in try Self.from(db, songID: songID) }
    }

    public func observeTo(songID: String) -> ValueObservation<ValueReducers.Fetch<[Transition]>> {
        ValueObservation.tracking { db in try Self.to(db, songID: songID) }
    }

    // MARK: Reads

    public func all() throws -> [Transition] {
        try writer.read(Self.all)
    }

    public func from(songID: String) throws -> [Transition] {
        try writer.read { db in try Self.from(db, songID: songID) }
    }

    public func to(songID: String) throws -> [Transition] {
        try writer.read { db in try Self.to(db, songID: songID) }
    }

    public func transition(id: String) throws -> Transition? {
        try writer.read { db in try Self.transition(db, id: id) }
    }

    public func count() throws -> Int {
        try writer.read(Self.count)
    }

    // MARK: Writes

    /// Inserts or replaces the transition. Its ID is derived from `from`, `to` and `kind` first, so the row
    /// always sits under the deterministic ID.
    public func save(_ transition: Transition) throws {
        try writer.write { db in try TransitionRecord(transition.withDerivedID()).save(db) }
    }

    /// Tombstones the transition for sync. Returns false when there was no live transition with `id`.
    @discardableResult
    public func delete(id: String, at date: Date = Date()) throws -> Bool {
        try writer.write { db in try Self.tombstone(db, ids: [id], at: date) > 0 }
    }

    static func tombstone(_ db: Database, ids: some Collection<String>, at date: Date) throws -> Int {
        guard !ids.isEmpty else { return 0 }
        let stamp = EpochMilliseconds.milliseconds(date)
        return try live.filter(keys: ids).updateAll(
            db, StoreColumn.deletedAt.set(to: stamp), StoreColumn.updatedAt.set(to: stamp),
            StoreColumn.v.set(to: StarhopSchema.recordVersion)
        )
    }
}
