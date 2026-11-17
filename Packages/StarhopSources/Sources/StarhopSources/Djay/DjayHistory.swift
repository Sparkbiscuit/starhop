import Foundation

/// When a play into the next counts as a transition (docs/spec/sources.md, "History").
public struct DjayHistoryRules: Sendable, Hashable {
    /// The first song played at least this long, in seconds...
    public var minimumPlay: TimeInterval
    /// ...or at least this share of its length.
    public var minimumShare: Double

    public init(minimumPlay: TimeInterval = 60, minimumShare: Double = 0.3) {
        self.minimumPlay = minimumPlay
        self.minimumShare = minimumShare
    }

    /// The spec's rules: 60 seconds or 30%.
    public static let standard = DjayHistoryRules()
}

/// djay's play history into suggested transitions (docs/spec/sources.md, "History"; research
/// bpm-key-program.md section 6). The history is mostly browsing and skipping (a median 81 seconds between
/// loads on Nick's Mac), so only a pair that looks like a real mix counts. Within a session, A then B, the
/// next play after A, is suggested only when:
/// - they're on different decks,
/// - they're different songs,
/// - A played at least 60 seconds or 30% of its length before B came in, and
/// - B came in before A's length was up.
///
/// A's play time is measured from its start to B's, the only times the history keeps. A song whose length
/// isn't known is never suggested from. Pairs rank by how many sessions they happened in, then how often,
/// then the most recent. They're always suggestions to confirm, never saved on their own.
public enum DjayHistory {
    /// The suggested transitions in `plays`, best first. `durations` gives a song's length by title ID when
    /// a play doesn't carry its own.
    public static func suggestions(
        from plays: [DjayPlay],
        durations: [String: TimeInterval] = [:],
        rules: DjayHistoryRules = .standard
    ) -> [DjaySuggestedTransition] {
        struct Pair: Hashable {
            var from: String
            var to: String
        }
        var found: [Pair: DjaySuggestedTransition] = [:]
        var sessionsByPair: [Pair: Set<String>] = [:]

        for session in Dictionary(grouping: plays, by: \.sessionID).values {
            let ordered = session.sorted { ($0.startTime, $0.itemID) < ($1.startTime, $1.itemID) }
            for (first, second) in zip(ordered, ordered.dropFirst()) {
                let length = first.duration ?? durations[first.titleID]
                guard qualifies(first, then: second, length: length, rules: rules) else { continue }
                let pair = Pair(from: first.titleID, to: second.titleID)
                sessionsByPair[pair, default: []].insert(first.sessionID)
                if var suggestion = found[pair] {
                    suggestion.playCount += 1
                    suggestion.firstPlayed = min(suggestion.firstPlayed, second.startTime)
                    suggestion.lastPlayed = max(suggestion.lastPlayed, second.startTime)
                    found[pair] = suggestion
                } else {
                    found[pair] = DjaySuggestedTransition(
                        fromTitleID: pair.from, toTitleID: pair.to, sessionCount: 0, playCount: 1,
                        firstPlayed: second.startTime, lastPlayed: second.startTime
                    )
                }
            }
        }

        return found.map { pair, suggestion in
            var suggestion = suggestion
            suggestion.sessionCount = sessionsByPair[pair]?.count ?? 0
            return suggestion
        }
        .sorted { a, b in
            if a.sessionCount != b.sessionCount { return a.sessionCount > b.sessionCount }
            if a.playCount != b.playCount { return a.playCount > b.playCount }
            if a.lastPlayed != b.lastPlayed { return a.lastPlayed > b.lastPlayed }
            return (a.fromTitleID, a.toTitleID) < (b.fromTitleID, b.toTitleID)
        }
    }

    /// True when `first` then `second` looks like a mix rather than browsing. `length` is the first song's,
    /// in seconds.
    public static func qualifies(
        _ first: DjayPlay,
        then second: DjayPlay,
        length: TimeInterval?,
        rules: DjayHistoryRules = .standard
    ) -> Bool {
        guard first.titleID != second.titleID else { return false }
        guard let firstDeck = first.deck, let secondDeck = second.deck, firstDeck != secondDeck else { return false }
        guard let length, length.isFinite, length > 0 else { return false }
        let played = second.startTime.timeIntervalSince(first.startTime)
        guard played.isFinite, played > 0, played < length else { return false }
        return played >= rules.minimumPlay || played >= rules.minimumShare * length
    }
}
