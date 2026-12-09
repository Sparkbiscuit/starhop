import Foundation

/// When to ask for an App Store rating (docs/status.md, 2026-11-28): after something worked, never at the
/// start, never in the way, and once at most for each version of the app. Pure logic, so it's tested without
/// a screen; the app's `ReviewPrompt` keeps the record and asks the system (`requestReview`).
///
/// A good moment is one of four (1.1.1 added the last two, and brought the saved transitions down from ten):
/// - a Booth night ended with at least three transitions played (`ReviewMoment.boothNightEnded`);
/// - a transition was just saved, and the library holds at least three (`ReviewMoment.transitionSaved`);
/// - a set of at least eight songs was finished: the last of its pairs got a verdict (`PairVerdicts`), or the
///   set was saved to Apple Music (`ReviewMoment.setFinished`);
/// - Try Next was opened, and has now been opened on at least three different songs (`ReviewMoment.tryNextOpened`;
///   the record keeps which, `ReviewPromptRecord.tryNextSongs`).
///
/// And all of these hold at that moment:
/// - It isn't the first session: the app has been opened in at least two separate stretches (leaving it for
///   more than half an hour starts another), and the first open was a day ago or more.
/// - Nothing is in the way: no `ReviewBlocker` is held (onboarding, a purchase).
/// - This version of the app hasn't asked yet (`lastAskedVersion`, the marketing version).
///
/// The system limits itself too (three requests a year), so a request here may still show nothing; it counts as
/// asked either way.
public struct ReviewPromptPolicy: Sendable, Hashable {
    /// How many separate sessions the app has been opened in before a request.
    public var minimumSessions = 2
    /// How long after the first open a request can come.
    public var minimumTimeSinceFirstOpen: TimeInterval = 24 * 60 * 60
    /// Away from the app for longer than this, and the next open is a new session.
    public var sessionGap: TimeInterval = 30 * 60
    /// Transitions played in a night, for `boothNightEnded`: one song mixed into the next is one.
    public var minimumTransitionsPlayed = 3
    /// Transitions in the library, for `transitionSaved`.
    public var minimumTransitionsSaved = 3
    /// Songs in a set, for `setFinished`.
    public var minimumSetSongs = 8
    /// Different songs Try Next has been opened on, for `tryNextOpened`.
    public var minimumTryNextSongs = 3

    public static let standard = ReviewPromptPolicy()

    public init() {}

    // MARK: - Sessions

    /// The app came to the front (`coldLaunch`: the first time since the process started). A new session
    /// starts when it has never been open, or was away for longer than `sessionGap`; coming back from a
    /// quick look at another app, the system dimming the screen, or a second window coming forward doesn't.
    /// Staying in front all evening is one session, whatever its length. A launch with no record of the app
    /// ever going to the background (it was closed from the front, or crashed) is a new session too.
    public func becameActive(_ record: ReviewPromptRecord, at date: Date, coldLaunch: Bool = false) -> ReviewPromptRecord {
        var next = record
        if next.firstOpen == nil { next.firstOpen = date }
        let isNewSession: Bool
        if next.sessions == 0 {
            isNewSession = true
        } else if let lastLeft = next.lastLeft {
            isNewSession = date.timeIntervalSince(lastLeft) > sessionGap
        } else {
            isNewSession = coldLaunch
        }
        if isNewSession { next.sessions += 1 }
        // In front again: not away any more, so the next window to come forward isn't measured against an old exit.
        next.lastLeft = nil
        return next
    }

    /// The app went to the background.
    public func left(_ record: ReviewPromptRecord, at date: Date) -> ReviewPromptRecord {
        var next = record
        next.lastLeft = date
        return next
    }

    // MARK: - Asking

    /// Whether `moment` is good enough, and nothing is against it, to ask now.
    public func shouldAsk(
        at moment: ReviewMoment, record: ReviewPromptRecord, appVersion: String, now: Date,
        blockers: Set<ReviewBlocker> = []
    ) -> Bool {
        guard blockers.isEmpty, qualifies(moment) else { return false }
        guard record.lastAskedVersion != appVersion else { return false }
        guard record.sessions >= minimumSessions else { return false }
        guard let firstOpen = record.firstOpen, now.timeIntervalSince(firstOpen) >= minimumTimeSinceFirstOpen else {
            return false
        }
        return true
    }

    /// Whether the moment itself is a good one, before anything about the person or the app.
    public func qualifies(_ moment: ReviewMoment) -> Bool {
        switch moment {
        case let .boothNightEnded(transitionsPlayed): transitionsPlayed >= minimumTransitionsPlayed
        case let .transitionSaved(total): total >= minimumTransitionsSaved
        case let .setFinished(songs): songs >= minimumSetSongs
        case let .tryNextOpened(songs): songs >= minimumTryNextSongs
        }
    }

    // MARK: - Try Next

    /// Try Next was opened on `songID`: the record keeps it among the songs Try Next has been opened on, once each,
    /// and only as many as `tryNextOpened` needs (a song past them changes nothing, so the record stays small).
    public func openedTryNext(_ record: ReviewPromptRecord, on songID: String) -> ReviewPromptRecord {
        guard !songID.isEmpty, !record.tryNextSongs.contains(songID), record.tryNextSongs.count < minimumTryNextSongs else {
            return record
        }
        var next = record
        next.tryNextSongs.append(songID)
        return next
    }

    /// The request was made for `appVersion`.
    public func asked(_ record: ReviewPromptRecord, appVersion: String, at date: Date) -> ReviewPromptRecord {
        var next = record
        next.lastAskedVersion = appVersion
        next.lastAskedAt = date
        return next
    }
}

/// Something that went well enough to ask after.
public enum ReviewMoment: Sendable, Hashable {
    /// A Booth night ended: how many transitions it played (songs mixed in after the first).
    case boothNightEnded(transitionsPlayed: Int)
    /// A transition was saved: how many the library holds now.
    case transitionSaved(total: Int)
    /// A set was finished, every pair in it with a verdict or the set saved to Apple Music: how many songs it holds.
    case setFinished(songs: Int)
    /// Try Next was opened: on how many different songs so far (`ReviewPromptRecord.tryNextSongs`).
    case tryNextOpened(songs: Int)
}

/// What holds a request back while it's up: the first-run flow, anything where money changes hands, and the
/// Mac's Booth window (a night is never interrupted; on iOS the host waits for Booth to close instead).
public enum ReviewBlocker: String, Sendable, Hashable, CaseIterable {
    case onboarding
    case purchase
    case booth
}

/// What the policy remembers between launches. Small, and kept as JSON in UserDefaults.
public struct ReviewPromptRecord: Codable, Sendable, Hashable {
    /// The first time the app came to the front.
    public var firstOpen: Date?
    /// How many separate sessions the app has been opened in.
    public var sessions: Int
    /// The last time the app went to the background.
    public var lastLeft: Date?
    /// The marketing version a request was last made for.
    public var lastAskedVersion: String?
    public var lastAskedAt: Date?
    /// The songs Try Next has been opened on, by ID, once each and in the order opened (`openedTryNext`).
    public var tryNextSongs: [String]

    public init(
        firstOpen: Date? = nil, sessions: Int = 0, lastLeft: Date? = nil, lastAskedVersion: String? = nil,
        lastAskedAt: Date? = nil, tryNextSongs: [String] = []
    ) {
        self.firstOpen = firstOpen
        self.sessions = sessions
        self.lastLeft = lastLeft
        self.lastAskedVersion = lastAskedVersion
        self.lastAskedAt = lastAskedAt
        self.tryNextSongs = tryNextSongs
    }

    /// By hand, so a record written before a field existed (1.1's has no `tryNextSongs`) still reads, with the
    /// field empty: a record that failed to read would start over, as a first session.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            firstOpen: try c.decodeIfPresent(Date.self, forKey: .firstOpen),
            sessions: try c.decode(.sessions, default: 0),
            lastLeft: try c.decodeIfPresent(Date.self, forKey: .lastLeft),
            lastAskedVersion: try c.decodeIfPresent(String.self, forKey: .lastAskedVersion),
            lastAskedAt: try c.decodeIfPresent(Date.self, forKey: .lastAskedAt),
            tryNextSongs: try c.decode(.tryNextSongs, default: [])
        )
    }
}

/// A verdict on a pair: the DJ tried the transition and said how it went. Rated, or marked Tested or Played; an
/// idea, or a pair only heard at a party, has none yet. A set is finished, for the rating prompt, once every pair in
/// it has one.
public enum PairVerdicts {
    /// Whether `transition` carries a verdict.
    public static func isJudged(_ transition: Transition) -> Bool {
        isVerdict(status: transition.status, rating: transition.rating.value)
    }

    /// Whether a status and a rating (0 to 5) together make a verdict: what a change is about to write.
    public static func isVerdict(status: TransitionStatus, rating: Int) -> Bool {
        rating > 0 || status >= .tested
    }

    /// The biggest set in `setlists` that has `from` then `to` side by side and a verdict on every pair: how many
    /// songs it holds. Nil when no set does. Only songs still in the library count (`isLive`), as a set's page
    /// shows them; `saved` finds the transition a pair is joined by, as the page does.
    public static func finishedSetSongs(
        holding from: String, _ to: String, in setlists: [Setlist], isLive: (String) -> Bool,
        saved: (String, String) -> Transition?
    ) -> Int? {
        var biggest: Int?
        for setlist in setlists where setlist.deletedAt == nil {
            let songs = setlist.songIDs.filter(isLive)
            let pairs = Array(zip(songs, songs.dropFirst()))
            guard pairs.contains(where: { $0.0 == from && $0.1 == to }) else { continue }
            let judged = pairs.allSatisfy { pair in saved(pair.0, pair.1).map(isJudged) ?? false }
            if judged { biggest = max(biggest ?? 0, songs.count) }
        }
        return biggest
    }
}
