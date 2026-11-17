import Foundation

/// A saved transition or mashup between two songs (docs/spec/data-model.md, Transitions).
///
/// The ID is derived from `from`, `to` and `kind` (`TransitionID`), so those three are constants: re-keying
/// a song makes a new transition rather than editing one. `from` and `to` are plain song ID strings, so a
/// transition can arrive by sync before its songs do.
public struct Transition: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let from: String
    public let to: String
    public let kind: TransitionKind
    /// Flames, 0 to 5.
    public var rating: Rating
    /// A planning note for the DJ; nothing plays it.
    public var technique: Technique?
    public var bars: Int?
    /// Seconds into `from`.
    public var outAt: Double?
    /// Seconds into `to`.
    public var inAt: Double?
    public var notes: String
    /// The key the From song is played in for this transition, when it isn't its own (pitched or shifted on
    /// the decks): nil plays it as it is. Nick, 2026-11-17: "plan to play Wasted in G flat rather than D".
    public var fromKey: MusicalKey?
    /// The key the To song is played in for this transition, when it isn't its own; nil plays it as it is.
    /// The song keeps its own key everywhere else (the sky, the Library): this belongs to the hop.
    public var toKey: MusicalKey?
    /// Only ever moves forward; see `TransitionStatus.advanced(to:)`.
    public var status: TransitionStatus
    public var source: TransitionSource
    /// The web's `highlighted`.
    public var starred: Bool
    public var createdAt: Date
    public var updatedAt: Date
    /// The sync tombstone.
    public var deletedAt: Date?

    public init(
        from: String,
        to: String,
        kind: TransitionKind = .transition,
        rating: Rating = .unrated,
        technique: Technique? = nil,
        bars: Int? = nil,
        outAt: Double? = nil,
        inAt: Double? = nil,
        notes: String = "",
        fromKey: MusicalKey? = nil,
        toKey: MusicalKey? = nil,
        status: TransitionStatus = .idea,
        source: TransitionSource = .manual,
        starred: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date? = nil,
        deletedAt: Date? = nil
    ) {
        self.id = TransitionID.make(from: from, to: to, kind: kind)
        self.from = from
        self.to = to
        self.kind = kind
        self.rating = rating
        self.technique = technique
        self.bars = bars
        self.outAt = outAt
        self.inAt = inAt
        self.notes = notes
        self.fromKey = fromKey
        self.toKey = toKey
        self.status = status
        self.source = source
        self.starred = starred
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.deletedAt = deletedAt
    }

    /// A stored ID is kept as it is (it's the record name); a record without one gets the derived ID.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let from = try c.decode(String.self, forKey: .from)
        let to = try c.decode(String.self, forKey: .to)
        let kind = try c.decode(.kind, default: TransitionKind.transition)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? TransitionID.make(from: from, to: to, kind: kind)
        self.from = from
        self.to = to
        self.kind = kind
        self.rating = try c.decode(.rating, default: Rating.unrated)
        self.technique = try c.decodeIfPresent(Technique.self, forKey: .technique)
        self.bars = try c.decodeIfPresent(Int.self, forKey: .bars)
        self.outAt = try c.decodeIfPresent(Double.self, forKey: .outAt)
        self.inAt = try c.decodeIfPresent(Double.self, forKey: .inAt)
        self.notes = try c.decode(.notes, default: "")
        self.fromKey = try c.decodeIfPresent(MusicalKey.self, forKey: .fromKey)
        self.toKey = try c.decodeIfPresent(MusicalKey.self, forKey: .toKey)
        self.status = try c.decode(.status, default: TransitionStatus.idea)
        self.source = try c.decode(.source, default: TransitionSource.manual)
        self.starred = try c.decode(.starred, default: false)
        self.createdAt = try c.decode(Date.self, forKey: .createdAt)
        self.updatedAt = try c.decode(Date.self, forKey: .updatedAt)
        self.deletedAt = try c.decodeIfPresent(Date.self, forKey: .deletedAt)
    }

    /// True once the transition is tombstoned for sync.
    public var isDeleted: Bool {
        deletedAt != nil
    }
}

public enum TransitionKind: String, Codable, Sendable, Hashable, CaseIterable {
    /// A mix from one song into the next. Directed.
    case transition
    /// Two songs played over each other. Undirected: its ID sorts the pair.
    case mashup
}

/// How far a transition has got. Comparable in this order, so a merge keeps the furthest and the status
/// never moves backwards (docs/spec/data-model.md, Storage and sync).
public enum TransitionStatus: String, Codable, Sendable, Hashable, CaseIterable, Comparable {
    case idea
    /// Captured with Shazam at a party (1.1).
    case heard
    case tested
    case played

    private var order: Int {
        switch self {
        case .idea: 0
        case .heard: 1
        case .tested: 2
        case .played: 3
        }
    }

    public static func < (lhs: TransitionStatus, rhs: TransitionStatus) -> Bool {
        lhs.order < rhs.order
    }

    /// The later of the two: what a sync merge or an import keeps.
    public func advanced(to other: TransitionStatus) -> TransitionStatus {
        max(self, other)
    }
}

/// A planning note for how the DJ means to mix. Raw values match the web's `Technique`.
public enum Technique: String, Codable, Sendable, Hashable, CaseIterable {
    case blend
    case cut
    case echo
    case filter
    case loop
    case drop
    case acapella
    case spinback

    /// Cuts, drops and spinbacks hide a key clash, so the mix check halves the key weight for them
    /// (docs/spec/mix-check.md, Key).
    public var masksKeyClash: Bool {
        switch self {
        case .cut, .drop, .spinback: true
        case .blend, .echo, .filter, .loop, .acapella: false
        }
    }
}

/// Where a transition came from.
public enum TransitionSource: String, Codable, Sendable, Hashable, CaseIterable {
    case manual
    case notes
    case djayHistory
    case rekordboxHistory
    case playlistOrder
    /// Shazam capture (1.1).
    case shazam
}
