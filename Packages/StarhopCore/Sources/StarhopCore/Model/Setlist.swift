import Foundation

/// A set or a chain (docs/spec/data-model.md, Sets and chains). One type with a `kind`, because DJs prep
/// chains as often as whole sets. Named `Setlist` because `Set` is Swift's.
public struct Setlist: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable, Hashable, CaseIterable {
        /// A full set.
        case set
        /// A saved run of a few songs.
        case chain
    }

    /// A UUID string.
    public var id: String
    /// Both kinds count toward the free tier's one.
    public var kind: Kind
    public var name: String
    public var notes: String
    public var venue: String
    /// For "Friday's set" reminders.
    public var date: Date?
    /// The running order. It syncs as one field, so it can't scramble.
    public var items: [SetItem]
    /// The intended energy (1 to 10) at evenly spaced points from the first song to the last, for the mix
    /// check's energy slope. Nil means the default shape: build for two thirds, then hold.
    public var energyShape: [Double]?
    /// The web set's planned length, kept as it is.
    public var targetMinutes: Int?
    public var createdAt: Date
    public var updatedAt: Date
    /// The sync tombstone.
    public var deletedAt: Date?

    public init(
        id: String = UUID().uuidString,
        kind: Kind = .set,
        name: String,
        notes: String = "",
        venue: String = "",
        date: Date? = nil,
        items: [SetItem] = [],
        energyShape: [Double]? = nil,
        targetMinutes: Int? = nil,
        createdAt: Date = Date(),
        updatedAt: Date? = nil,
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.kind = kind
        self.name = name
        self.notes = notes
        self.venue = venue
        self.date = date
        self.items = items
        self.energyShape = energyShape
        self.targetMinutes = targetMinutes
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.deletedAt = deletedAt
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            kind: try c.decode(.kind, default: Kind.set),
            name: try c.decode(.name, default: ""),
            notes: try c.decode(.notes, default: ""),
            venue: try c.decode(.venue, default: ""),
            date: try c.decodeIfPresent(Date.self, forKey: .date),
            items: try c.decode(.items, default: []),
            energyShape: try c.decodeIfPresent([Double].self, forKey: .energyShape),
            targetMinutes: try c.decodeIfPresent(Int.self, forKey: .targetMinutes),
            createdAt: try c.decode(Date.self, forKey: .createdAt),
            updatedAt: try c.decode(Date.self, forKey: .updatedAt),
            deletedAt: try c.decodeIfPresent(Date.self, forKey: .deletedAt)
        )
    }

    /// The song IDs in running order.
    public var songIDs: [String] {
        items.map(\.songID)
    }

    /// True once the set is tombstoned for sync.
    public var isDeleted: Bool {
        deletedAt != nil
    }
}

/// One slot in a set. `itemID` is the slot's own identity, so the same song can appear twice.
public struct SetItem: Codable, Sendable, Hashable, Identifiable {
    public var itemID: String
    public var songID: String
    public var note: String

    public var id: String {
        itemID
    }

    public init(itemID: String = UUID().uuidString, songID: String, note: String = "") {
        self.itemID = itemID
        self.songID = songID
        self.note = note
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            itemID: try c.decode(String.self, forKey: .itemID),
            songID: try c.decode(String.self, forKey: .songID),
            note: try c.decode(.note, default: "")
        )
    }
}
