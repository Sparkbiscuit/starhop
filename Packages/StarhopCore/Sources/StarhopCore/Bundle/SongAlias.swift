import Foundation

/// A re-keyed song's old ID and the ID it moved to (docs/spec/data-model.md, Song IDs).
///
/// When a song gains a better ID (a placeholder gets matched, a file song turns up on Apple Music), its
/// transitions and set slots move to the new ID and an alias records the move. Aliases sync, so another
/// device re-keys the same way, and an import that still names the old ID lands on the new one.
public struct SongAlias: Codable, Sendable, Hashable, Identifiable {
    public var oldID: String
    public var newID: String
    public var createdAt: Date

    public var id: String {
        oldID
    }

    public init(oldID: String, newID: String, createdAt: Date) {
        self.oldID = oldID
        self.newID = newID
        self.createdAt = createdAt
    }
}

/// Looks song IDs up through a set of aliases, following chains (A moved to B, then B to C).
public struct SongAliasMap: Sendable, Hashable {
    private var next: [String: String]

    public init(_ aliases: some Sequence<SongAlias>) {
        var next: [String: String] = [:]
        for alias in aliases where alias.oldID != alias.newID {
            next[alias.oldID] = alias.newID
        }
        self.next = next
    }

    public var isEmpty: Bool {
        next.isEmpty
    }

    /// The ID a song lives under now: `id` itself when no alias names it. A cycle, which a sync conflict
    /// could in principle produce, stops at the last ID before it repeats.
    public func resolve(_ id: String) -> String {
        var current = id
        var seen: Set<String> = [id]
        while let target = next[current], seen.insert(target).inserted {
            current = target
        }
        return current
    }
}
