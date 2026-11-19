import Foundation
import StarhopCore
import Synchronization
import Testing
@testable import StarhopStore

/// When the engine fetches and sends (`SyncScheduler`): CKSyncEngine's automatic sync only fetched after a
/// push, so a device opened after the other one changed something never saw it (the soak, 2026-11-18).
@Suite("Sync: when to fetch and send")
struct SyncSchedulerTests {
    final class Calls: Sendable {
        private let log = Mutex<[String]>([])
        /// Sends still to fail, one each.
        let failing = Mutex(0)
        /// What `hasChangesToSend` answers.
        let leftBehind = Mutex(false)

        func note(_ call: String) {
            log.withLock { $0.append(call) }
        }

        var all: [String] {
            log.withLock { $0 }
        }

        func count(_ call: String) -> Int {
            all.filter { $0 == call }.count
        }
    }

    struct Offline: Error {}

    static let fast = SyncScheduler.Timing(gather: .milliseconds(10), firstRetry: .milliseconds(60), longestRetry: .milliseconds(240))

    func scheduler(_ calls: Calls, timing: SyncScheduler.Timing = fast, fetchTakes: Duration = .zero) -> SyncScheduler {
        SyncScheduler(
            timing: timing,
            fetch: {
                calls.note("fetch")
                if fetchTakes > .zero {
                    try await Task.sleep(for: fetchTakes)
                    calls.note("fetched")
                }
            },
            send: {
                calls.note("send")
                let fails = calls.failing.withLock { left -> Bool in
                    guard left > 0 else { return false }
                    left -= 1
                    return true
                }
                if fails { throw Offline() }
            },
            hasChangesToSend: { calls.leftBehind.withLock { $0 } }
        )
    }

    /// Waits until `condition` holds (up to `limit`), so a slow, busy machine waits longer rather than failing.
    /// Bounds the other way are safe: a sleep never comes back early.
    func eventually(_ limit: Duration = .seconds(5), _ condition: () -> Bool) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + limit
        while !condition(), clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test("Launch and coming to the front fetch first, then send")
    func syncNow() async throws {
        let calls = Calls()
        let scheduler = scheduler(calls)
        await scheduler.syncNow()
        try await eventually { calls.count("send") > 0 }
        try await Task.sleep(for: .milliseconds(100))
        #expect(calls.all == ["fetch", "send"])
    }

    @Test("Fetches asked for while one runs make one more after it, not one each")
    func fetchesCoalesce() async throws {
        let calls = Calls()
        let scheduler = scheduler(calls, fetchTakes: .milliseconds(150))
        async let first: Void = scheduler.fetchNow()
        try await eventually { calls.count("fetch") > 0 }
        async let second: Void = scheduler.fetchNow()
        async let third: Void = scheduler.fetchNow()
        _ = await (first, second, third)
        #expect(calls.count("fetch") == 2)
        #expect(await scheduler.fetchCount == 2)
    }

    @Test("Changes handed over while the launch's fetch is out wait for it, so they go up merged")
    func sendWaitsForFetch() async throws {
        let calls = Calls()
        let scheduler = scheduler(calls, fetchTakes: .milliseconds(150))
        async let launch: Void = scheduler.syncNow()
        try await eventually { calls.count("fetch") > 0 }
        await scheduler.sendSoon()
        _ = await launch
        try await eventually { calls.count("send") > 0 }
        // No send before the fetch is in. (The launch's own request may add a second send of nothing.)
        #expect(Array(calls.all.prefix(3)) == ["fetch", "fetched", "send"])
    }

    @Test("A burst of changes goes up in one send")
    func burst() async throws {
        let calls = Calls()
        let gathering = SyncScheduler.Timing(gather: .milliseconds(300), firstRetry: .seconds(30), longestRetry: .seconds(30))
        let scheduler = scheduler(calls, timing: gathering)
        for _ in 0..<5 { await scheduler.sendSoon() }
        try await eventually { calls.count("send") > 0 }
        try await Task.sleep(for: .milliseconds(400))
        #expect(calls.count("send") == 1)
    }

    @Test("A send that keeps failing backs off instead of spinning, and goes through once it can")
    func backsOff() async throws {
        let calls = Calls()
        calls.failing.withLock { $0 = 3 }
        let scheduler = scheduler(calls)
        let clock = ContinuousClock()
        let start = clock.now
        await scheduler.sendSoon()
        try await eventually(.seconds(10)) { calls.count("send") == 4 }
        // Waits of 60, 120 and 240ms between the four tries: backing off, not spinning.
        #expect(clock.now - start >= .milliseconds(420))
        try await Task.sleep(for: .milliseconds(600))
        #expect(calls.count("send") == 4, "the fourth went through, and nothing was left to send")
    }

    @Test("A send that leaves changes behind (a conflict merged) tries again, then stops once nothing is left")
    func changesLeftBehind() async throws {
        let calls = Calls()
        calls.leftBehind.withLock { $0 = true }
        let scheduler = scheduler(calls)
        await scheduler.sendSoon()
        try await eventually { calls.count("send") >= 2 }
        calls.leftBehind.withLock { $0 = false }
        try await Task.sleep(for: .milliseconds(600))
        let settled = calls.count("send")
        #expect(settled <= 5, "backing off, not spinning")
        try await Task.sleep(for: .milliseconds(600))
        #expect(calls.count("send") == settled, "nothing left, so no more sends")
    }

    @Test("Changes made while a send backs off wait for it; coming to the front cuts the backoff short")
    func syncNowCutsBackoff() async throws {
        let calls = Calls()
        calls.failing.withLock { $0 = 1 }
        let slow = SyncScheduler.Timing(gather: .milliseconds(10), firstRetry: .seconds(30), longestRetry: .seconds(300))
        let scheduler = scheduler(calls, timing: slow)
        await scheduler.sendSoon()
        try await eventually { calls.count("send") > 0 }
        await scheduler.sendSoon()
        try await Task.sleep(for: .milliseconds(200))
        #expect(calls.all == ["send"], "a new change doesn't cut the backoff, so a failing send can't spin")
        await scheduler.syncNow()
        try await eventually { calls.all.count >= 3 }
        #expect(calls.all == ["send", "fetch", "send"])
    }
}

/// The scheduler over the two-device fake: what the app does at launch, with no push and no explicit sync.
@Suite("Sync: two devices, launch")
struct SyncLaunchFetchTests {
    let cloud = FakeCloud()
    let clock = TestClock()

    func scheduler(for device: Device) -> SyncScheduler {
        let engine = device.engine
        return SyncScheduler(
            timing: SyncSchedulerTests.fast,
            fetch: { try await engine.fetchChanges() },
            send: { try await engine.sendChanges() },
            hasChangesToSend: { !engine.pendingChanges.isEmpty }
        )
    }

    @Test("A device opened after the other changed something has it once the launch's fetch is done")
    func launchFetches() async throws {
        let phone = try await Device.make("phone", cloud: cloud, clock: clock)
        let mac = try await Device.make("mac", cloud: cloud, clock: clock)
        try phone.editor.addSongs([catalogSong(1, title: "Ritual", at: clock.now), catalogSong(2, title: "Saving Up", at: clock.now)], at: clock.tick())
        let id = try phone.editor.addTransition(from: "am:1", to: "am:2", at: clock.tick()).transition.id
        try await settle(phone, mac)

        // The Mac quits; the phone rates the transition and sends it.
        try phone.editor.updateTransition(id: id, at: clock.tick()) { $0.rating = 5 }
        try await phone.sync()

        // The Mac opens again on its saved state, and does only what the app does at launch.
        let reopened = try await Device.make("mac", cloud: cloud, clock: clock, database: mac.database)
        #expect(try reopened.transition(id)?.rating != 5)
        await scheduler(for: reopened).syncNow()
        #expect(try reopened.transition(id)?.rating == 5)
    }

    @Test("Edits go up with no one asking: each change handed to the engine is sent soon after")
    func editsGoUp() async throws {
        let phone = try await Device.make("phone", cloud: cloud, clock: clock)
        let scheduler = scheduler(for: phone)
        try phone.editor.addSongs([catalogSong(1, title: "Ritual", at: clock.now)], at: clock.tick())
        try await phone.coordinator.localChangesDidCommit()
        await scheduler.sendSoon()
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(5)
        while try phone.pendingCount() > 0, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await cloud.record("am:1") != nil)
        #expect(try phone.pendingCount() == 0)
    }
}
