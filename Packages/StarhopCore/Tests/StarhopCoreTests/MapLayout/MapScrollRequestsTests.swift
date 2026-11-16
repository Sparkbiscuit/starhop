import Testing
@testable import StarhopCore

@Suite("MapScrollRequests: the camera and its scroll view settle")
struct MapScrollRequestsTests {
    /// The jump to Wayside on iPhone, from the freeze's probe log: the scroll view sat at (169, 242) and was
    /// asked for (169, 186).
    private let live = MapPoint(x: 169, y: 242)
    private let wayside = MapPoint(x: 169, y: 186)
    private let elsewhere = MapPoint(x: 169, y: 120)

    @Test("The freeze: the same point asked for again, before the scroll view answers, sends nothing")
    func samePointTwice() {
        var requests = MapScrollRequests()
        #expect(requests.ask(wayside, live: live) == .now)
        // viewportChanged in the update that moved the insets (seed 6 in the probe log).
        #expect(requests.ask(wayside, live: live) == .none)
        #expect(requests.ask(MapPoint(x: 169.4, y: 186.6), live: live) == .none)
        #expect(requests.flush() == nil)
    }

    @Test("A new point while a request is out waits for the next turn, once, and the latest is sent")
    func newPointWaits() {
        var requests = MapScrollRequests()
        #expect(requests.ask(wayside, live: live) == .now)
        #expect(requests.ask(elsewhere, live: live) == .nextTurn)
        let latest = MapPoint(x: 100, y: 100)
        #expect(requests.ask(latest, live: live) == .none)
        #expect(requests.flush() == latest)
        #expect(requests.flush() == nil)
    }

    @Test("Where the scroll view already is, nothing is sent")
    func alreadyThere() {
        var requests = MapScrollRequests()
        #expect(requests.ask(live, live: live) == .none)
        #expect(requests.pending == nil)
    }

    @Test("A placement is re-sent until it's reached")
    func resentUntilReached() {
        var requests = MapScrollRequests()
        #expect(requests.ask(wayside, live: .zero) == .now)
        // The scroll view dropped part of it as it appeared.
        #expect(requests.reported(MapPoint(x: 169, y: 0)) == .resend)
        // Another report before the turn comes: still one re-send.
        #expect(requests.reported(MapPoint(x: 169, y: 0)) == .waiting)
        #expect(requests.flush() == wayside)
        #expect(requests.reported(wayside) == .reached)
        #expect(requests.pending == nil)
        // There now: asking for it again sends nothing.
        #expect(requests.ask(wayside, live: wayside) == .none)
    }

    @Test("Re-sends are bounded: after three the camera gives up, and says where it stayed")
    func resendsBounded() {
        var requests = MapScrollRequests()
        let stuck = MapPoint(x: 169, y: 0)
        #expect(requests.ask(wayside, live: .zero) == .now)
        for _ in 0..<MapScrollRequests.resendLimit {
            #expect(requests.reported(stuck) == .resend)
            #expect(requests.flush() == wayside)
        }
        #expect(requests.reported(stuck) == .gaveUp(wayside))
        #expect(requests.reported(stuck) == .reached)
        #expect(requests.flush() == nil)
    }

    @Test("A scroll the model animates isn't re-sent on the way, and asking for its point sends nothing")
    func animatedNotResent() {
        var requests = MapScrollRequests()
        requests.sent(wayside)
        for y in stride(from: 240.0, to: 190, by: -10) {
            #expect(requests.reported(MapPoint(x: 169, y: y)) == .waiting)
        }
        #expect(requests.ask(wayside, live: MapPoint(x: 169, y: 200)) == .none)
        #expect(requests.reported(wayside) == .reached)
    }

    @Test("A request the model sends itself calls off a scheduled send of an older one")
    func sentCallsOffFlush() {
        var requests = MapScrollRequests()
        #expect(requests.ask(wayside, live: live) == .now)
        #expect(requests.ask(elsewhere, live: live) == .nextTurn)
        requests.sent(MapPoint(x: 50, y: 50))
        #expect(requests.flush() == nil)
    }

    @Test("Once the user moves the map nothing is owed")
    func userMoved() {
        var requests = MapScrollRequests()
        #expect(requests.ask(wayside, live: live) == .now)
        #expect(requests.reported(live) == .resend)
        requests.userMoved()
        #expect(requests.flush() == nil)
        #expect(requests.reported(MapPoint(x: 10, y: 10)) == .reached)
    }

    @Test("Write-backs: only the user's are kept")
    func writeBacks() {
        var requests = MapScrollRequests()
        // The scroll view's answer to the latest request.
        #expect(requests.wroteBack(isLatest: true, byUser: false) == .drop)
        // An older request's answer.
        #expect(requests.wroteBack(isLatest: false, byUser: false) == .drop)
        // The user's scroll, and the same again.
        #expect(requests.wroteBack(isLatest: false, byUser: true) == .take)
        #expect(requests.wroteBack(isLatest: true, byUser: true) == .drop)
    }

    @Test("Write-backs are bounded in one turn, logged once, and counted afresh the next turn")
    func writeBacksBounded() {
        var requests = MapScrollRequests()
        #expect(requests.wroteBack(isLatest: false, byUser: true) == .take)
        #expect(requests.isFirstWriteBackThisTurn)
        for _ in 2...MapScrollRequests.writeBackLimit {
            #expect(requests.wroteBack(isLatest: false, byUser: true) == .take)
        }
        #expect(requests.wroteBack(isLatest: false, byUser: true) == .overLimit(log: true))
        #expect(requests.wroteBack(isLatest: false, byUser: true) == .overLimit(log: false))
        requests.turnEnded()
        #expect(requests.wroteBack(isLatest: false, byUser: true) == .take)
        #expect(requests.isFirstWriteBackThisTurn)
    }

    @Test("The freeze's loop ends: two answers owed for one point no longer flip the binding")
    func loopEnds() {
        // Without the ledger every write-back was stored, and the loop never ended.
        #expect(FakeScrollView.run(filtered: false, limit: 1000) == nil)
        // With it, the scroll view's two answers are dropped and it's done in two steps.
        #expect(FakeScrollView.run(filtered: true, limit: 1000) == 2)
    }
}

/// A stand-in for SwiftUI's scroll view and its `.scrollPosition` binding, as the freeze's samples and
/// probe logs showed them (UITests/README.md): the scroll view owes two requests for the same point, seeds 5
/// and 6, while the binding holds 6. It answers its requests in turn, writing each one's seed back into the
/// binding; whenever the binding changes, the binding's value becomes a new request at the back of the queue.
private enum FakeScrollView {
    /// Steps until nothing is owed, or nil if it's still going after `limit`.
    static func run(filtered: Bool, limit: Int) -> Int? {
        var requests = MapScrollRequests()
        var binding = 6
        var queue = [5, 6]
        for step in 1...limit {
            guard !queue.isEmpty else { return step - 1 }
            let seed = queue.removeFirst()
            let old = binding
            if filtered {
                if requests.wroteBack(isLatest: seed == binding, byUser: false) == .take { binding = seed }
            } else {
                binding = seed
            }
            if binding != old { queue.append(binding) }
        }
        return queue.isEmpty ? limit : nil
    }
}
