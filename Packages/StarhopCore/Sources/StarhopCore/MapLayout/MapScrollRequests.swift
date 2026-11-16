/// The map's camera requests to its scroll view, and what's made of the scroll view's answers, so the two
/// always settle (TestFlight build 40: Show on Map on Wayside while it played froze the app).
///
/// The camera is a `ScrollPosition` the model hands the canvas's scroll view. Each `scrollTo` is a new
/// request (a new seed), and the scroll view writes the position back into the model once it has acted on
/// one. When a second request went out before the scroll view had answered the first, inside the update
/// that moved its insets, the scroll view wrote the two seeds back in turn, each write redrew the canvas
/// and made a request again, and the main thread never left that update. So:
///
/// - The same point is never asked for twice: while a request for it is out, a later re-send covers a drop.
/// - A new point asked for while another request is still out goes on the next turn of the main queue,
///   once, whatever else is asked for before then; it's the latest that's sent.
/// - The model takes back only what the user did. A write-back of its own latest request changes nothing,
///   and one of an older request is stale, so neither is stored: the binding never flips between seeds.
/// - Backstops: a request is re-sent at most `resendLimit` times, and at most `writeBackLimit` write-backs
///   are looked at in one turn; past either, the model says so in the log and stops.
/// - Off screen (another tab, a page pushed over the map) the scroll view acts on nothing and reports
///   nothing, so what's owed is held there, not re-sent or given up on, and asked for again, afresh, once
///   the map is back (`hide()`, `show(live:)`).
/// - A request sent inside an animation is owed until the scroll view reports it got there or the
///   animation ends (`animationEnded(_:live:)`), so one it never reached doesn't stop a later placement
///   there.
///
/// Pure bookkeeping, in the scroll content's points; `MapModel` does the sending.
public struct MapScrollRequests: Sendable {
    /// Re-sends of one request the scroll view hasn't reached (it can drop part of a position it's given as
    /// it appears).
    public static let resendLimit = 3
    /// Write-backs looked at in one turn of the main queue. A user's scroll writes back a few at most.
    public static let writeBackLimit = 32
    /// How close counts as there, in points.
    public static let tolerance = 1.0

    /// What to do with a request.
    public enum Send: Sendable, Equatable {
        /// Send it now.
        case now
        /// Schedule one `flush()` on the next turn of the main queue.
        case nextTurn
        /// Nothing: it's out already, it's where the scroll view is, or a flush is already scheduled.
        case none
    }

    /// What a report from the scroll view comes to.
    public enum Report: Sendable, Equatable {
        /// It's where it was asked to be, or nothing was asked.
        case reached
        /// Not there yet, and nothing to do now: a send is scheduled, a scroll is under way, or the map is
        /// off screen.
        case waiting
        /// Schedule one `flush()` on the next turn of the main queue: it re-sends.
        case resend
        /// Re-sent `resendLimit` times and never reached: the camera stays where the scroll view put it.
        case gaveUp(MapPoint)
    }

    /// What to do with a position the scroll view wrote back.
    public enum WriteBack: Sendable, Equatable {
        /// Store it: the user moved the map.
        case take
        /// Leave the model as it is.
        case drop
        /// Leave the model as it is, past `writeBackLimit` this turn; `log` the first time.
        case overLimit(log: Bool)
    }

    /// The offset last asked for and not yet seen reached.
    public private(set) var pending: MapPoint?
    /// Whether `pending` is re-sent until it's reached: a placement is; a scroll the model animates (a hop,
    /// a zoom) isn't, since the scroll view reports every step of the way, unless the map is off screen.
    public private(set) var resendsPending = false
    public private(set) var resends = 0
    /// Counts what's been asked for, so an animation's end can tell whether its request is still the one
    /// pending (`sent(_:)`, `animationEnded(_:live:)`).
    public private(set) var requestID = 0
    /// Whether the map is on screen, where its scroll view acts on requests and reports.
    public private(set) var isShown = true
    /// `pending` is still to be sent, by the scheduled `flush()`.
    public private(set) var needsSend = false
    /// A `flush()` is scheduled.
    public private(set) var flushScheduled = false
    /// Write-backs seen since the last `turnEnded()`.
    public private(set) var writeBacks = 0

    public init() {}

    /// The camera should be at `offset`, without animation; the scroll view last reported `live`.
    public mutating func ask(_ offset: MapPoint, live: MapPoint) -> Send {
        if let pending {
            // Asked for already, and not yet answered: another request now is what fed the loop.
            if Self.close(pending, offset) { return .none }
            set(offset, resend: true)
            return scheduleSend()
        }
        if Self.close(live, offset) { return .none }
        set(offset, resend: true)
        return .now
    }

    /// The model sent a request now itself, inside a transaction with the rest of a change (a hop, a zoom,
    /// a pinch's end). It's what the camera is waiting for, and a scheduled send of an older one is called
    /// off. It isn't re-sent, unless the map is off screen, where nothing animates: then it's held like a
    /// placement and asked for again on return. Returns its ID, for `animationEnded(_:live:)`.
    @discardableResult
    public mutating func sent(_ offset: MapPoint) -> Int {
        set(offset, resend: !isShown)
        needsSend = false
        return requestID
    }

    /// The animation that carried request `id` has ended; the scroll view last reported `live`. The request
    /// is done with: reached, if `live` is there (a hop whose camera stays put has nothing to report), or
    /// else expired, since the scroll view never reported getting there (it can't when the target is out of
    /// its range). Nothing is owed either way, so a later placement for that point is sent. Returns the point
    /// that expired, if one did. A request held while the map is off screen doesn't expire; a newer one is
    /// left alone.
    @discardableResult
    public mutating func animationEnded(_ id: Int, live: MapPoint) -> MapPoint? {
        guard id == requestID, let pending, !resendsPending else { return nil }
        self.pending = nil
        return Self.close(live, pending) ? nil : pending
    }

    /// The scroll view reported `live`.
    public mutating func reported(_ live: MapPoint) -> Report {
        guard let pending else { return .reached }
        if Self.close(live, pending) {
            self.pending = nil
            needsSend = false
            return .reached
        }
        // Off screen the scroll view hasn't had its chance: nothing's counted until it's back.
        guard resendsPending, !needsSend, isShown else { return .waiting }
        guard resends < Self.resendLimit else {
            self.pending = nil
            return .gaveUp(pending)
        }
        resends += 1
        return scheduleSend() == .nextTurn ? .resend : .waiting
    }

    /// The scheduled turn has come: the offset to send now, if there's still one to send.
    public mutating func flush() -> MapPoint? {
        flushScheduled = false
        guard needsSend, let pending else { return nil }
        needsSend = false
        return pending
    }

    /// The map has gone off screen. Whatever is owed is held until it's back, an animated request included:
    /// its animation runs nowhere.
    public mutating func hide() {
        isShown = false
        if pending != nil { resendsPending = true }
    }

    /// The map is back on screen; the scroll view last reported `live`. What's still owed is asked for again,
    /// on the next turn of the main queue (the update that brought the map back may be moving its insets
    /// too), with its re-sends counted afresh. Nothing, if the map was on screen already.
    public mutating func show(live: MapPoint) -> Send {
        guard !isShown else { return .none }
        isShown = true
        guard let pending else { return .none }
        if Self.close(live, pending) {
            self.pending = nil
            needsSend = false
            return .none
        }
        resendsPending = true
        resends = 0
        return scheduleSend()
    }

    /// A finger, the trackpad or the keyboard moved the map: nothing the model asked for is owed now.
    public mutating func userMoved() {
        pending = nil
        needsSend = false
        resends = 0
    }

    /// The scroll view wrote a position back. `isLatest`: it's the model's latest request, unchanged (the
    /// scroll view acting on it). `byUser`: the user put it there.
    public mutating func wroteBack(isLatest: Bool, byUser: Bool) -> WriteBack {
        writeBacks += 1
        guard writeBacks <= Self.writeBackLimit else {
            return .overLimit(log: writeBacks == Self.writeBackLimit + 1)
        }
        guard byUser, !isLatest else { return .drop }
        return .take
    }

    /// True for the first write-back since the last `turnEnded()`: schedule one then.
    public var isFirstWriteBackThisTurn: Bool { writeBacks == 1 }

    /// A turn of the main queue has passed since the first write-back.
    public mutating func turnEnded() {
        writeBacks = 0
    }

    private mutating func set(_ offset: MapPoint, resend: Bool) {
        pending = offset
        resendsPending = resend
        resends = 0
        requestID += 1
    }

    private mutating func scheduleSend() -> Send {
        needsSend = true
        guard !flushScheduled else { return .none }
        flushScheduled = true
        return .nextTurn
    }

    private static func close(_ a: MapPoint, _ b: MapPoint) -> Bool {
        abs(a.x - b.x) <= tolerance && abs(a.y - b.y) <= tolerance
    }
}
