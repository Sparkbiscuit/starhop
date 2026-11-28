import Foundation

/// When to ask for an App Store rating (docs/status.md, 2026-11-28): after something worked, never at the
/// start, never in the way, and once at most for each version of the app. Pure logic, so it's tested without
/// a screen; the app's `ReviewPrompt` keeps the record and asks the system (`requestReview`).
///
/// A good moment is one of two:
/// - a Booth night ended with at least three transitions played (`ReviewMoment.boothNightEnded`);
/// - a transition was just saved, and the library holds at least ten (`ReviewMoment.transitionSaved`).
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
    public var minimumTransitionsSaved = 10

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
        }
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
}

/// What holds a request back while it's up: the first-run flow and anything where money changes hands.
public enum ReviewBlocker: String, Sendable, Hashable, CaseIterable {
    case onboarding
    case purchase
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

    public init(
        firstOpen: Date? = nil, sessions: Int = 0, lastLeft: Date? = nil, lastAskedVersion: String? = nil,
        lastAskedAt: Date? = nil
    ) {
        self.firstOpen = firstOpen
        self.sessions = sessions
        self.lastLeft = lastLeft
        self.lastAskedVersion = lastAskedVersion
        self.lastAskedAt = lastAskedAt
    }
}
