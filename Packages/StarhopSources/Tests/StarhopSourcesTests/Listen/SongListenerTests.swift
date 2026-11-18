import Foundation
import StarhopCore
import Synchronization
import Testing
@testable import StarhopSources

/// A session that answers what it's told after `delay`, or never; it records whether it was cancelled.
final class FakeSession: ListeningSession {
    private let answer: ListeningSessionResult?
    private let delay: Duration
    private let state = Mutex<(cancelled: Bool, waiting: CheckedContinuation<ListeningSessionResult, Never>?)>((false, nil))

    /// `answer` nil never answers until cancelled; `ignoresCancel` then never answers at all.
    init(_ answer: ListeningSessionResult?, after delay: Duration = .milliseconds(10)) {
        self.answer = answer
        self.delay = delay
    }

    var wasCancelled: Bool { state.withLock { $0.cancelled } }

    func result() async -> ListeningSessionResult {
        if let answer {
            try? await Task.sleep(for: delay)
            return answer
        }
        return await withCheckedContinuation { continuation in
            let cancelled = state.withLock { state in
                if state.cancelled { return true }
                state.waiting = continuation
                return false
            }
            if cancelled { continuation.resume(returning: .failed) }
        }
    }

    func cancel() {
        let waiting = state.withLock { state in
            state.cancelled = true
            defer { state.waiting = nil }
            return state.waiting
        }
        waiting?.resume(returning: .failed)
    }
}

/// A session that never answers, even when cancelled: a hung recogniser.
final class HungSession: ListeningSession {
    let cancelled = Mutex(false)
    func result() async -> ListeningSessionResult {
        await withCheckedContinuation { (_: CheckedContinuation<ListeningSessionResult, Never>) in }
    }

    func cancel() { cancelled.withLock { $0 = true } }
}

final class FakeMicrophone: MicrophonePermission {
    let current: MicrophoneStatus
    let answer: Bool
    let asked = Mutex(0)

    init(current: MicrophoneStatus, answer: Bool = true) {
        self.current = current
        self.answer = answer
    }

    func status() -> MicrophoneStatus { current }
    func request() async -> Bool {
        asked.withLock { $0 += 1 }
        return answer
    }
}

/// Makes sessions and counts them.
final class SessionMaker: Sendable {
    let made = Mutex<[any ListeningSession]>([])
    let make: @Sendable () -> any ListeningSession

    init(_ make: @escaping @Sendable () -> any ListeningSession) {
        self.make = make
    }

    func listener(_ microphone: some MicrophonePermission, limit: Duration = .seconds(5)) -> SongListener {
        SongListener(timeLimit: limit, microphone: microphone) { [self] in
            let session = make()
            made.withLock { $0.append(session) }
            return session
        }
    }

    var count: Int { made.withLock { $0.count } }
    var first: (any ListeningSession)? { made.withLock { $0.first } }
}

let ritual = HeardMatch(
    title: "Ritual", artist: "Tiësto, Jonas Blue & Rita Ora", appleMusicID: "1462299367", isrc: "NLZ541900255",
    appleMusicURL: URL(string: "https://music.apple.com/us/song/1462299367")
)

@Suite("Listen")
struct SongListenerTests {
    @Test("A match comes back as the song, and the session stops recording")
    func match() async {
        let maker = SessionMaker { FakeSession(.match(ritual)) }
        let outcome = await maker.listener(FakeMicrophone(current: .allowed)).listen()
        #expect(outcome == .matched(ritual))
        #expect(maker.count == 1)
        #expect((maker.first as? FakeSession)?.wasCancelled == true, "stops recording as soon as it has an answer")
    }

    @Test("Shazam finding nothing is no match; so is an audio error")
    func noMatch() async {
        #expect(await SessionMaker { FakeSession(.noMatch) }.listener(FakeMicrophone(current: .allowed)).listen() == .noMatch)
        #expect(await SessionMaker { FakeSession(.failed) }.listener(FakeMicrophone(current: .allowed)).listen() == .noMatch)
    }

    @Test("Nothing within the time limit is no match, and the session is stopped")
    func timeLimit() async {
        let maker = SessionMaker { FakeSession(nil) }
        let started = ContinuousClock.now
        let outcome = await maker.listener(FakeMicrophone(current: .allowed), limit: .milliseconds(150)).listen()
        #expect(outcome == .noMatch)
        #expect(ContinuousClock.now - started < .seconds(2))
        #expect((maker.first as? FakeSession)?.wasCancelled == true)
    }

    @Test("A session that hangs even when stopped can't hold Listen past its limit")
    func hungSession() async {
        let maker = SessionMaker { HungSession() }
        let started = ContinuousClock.now
        let outcome = await maker.listener(FakeMicrophone(current: .allowed), limit: .milliseconds(150)).listen()
        #expect(outcome == .noMatch)
        #expect(ContinuousClock.now - started < .seconds(2))
        #expect((maker.first as? HungSession)?.cancelled.withLock { $0 } == true)
    }

    @Test("Offline says so")
    func offline() async {
        #expect(await SessionMaker { FakeSession(.offline) }.listener(FakeMicrophone(current: .allowed)).listen() == .offline)
    }

    @Test("A refused microphone is denied, without asking again or recording")
    func denied() async {
        let maker = SessionMaker { FakeSession(.match(ritual)) }
        let microphone = FakeMicrophone(current: .denied)
        let listener = maker.listener(microphone)
        #expect(listener.isDenied)
        #expect(await listener.listen() == .denied)
        #expect(microphone.asked.withLock { $0 } == 0)
        #expect(maker.count == 0)
    }

    @Test("The first Listen asks for the microphone: a yes listens, a no is denied")
    func firstAsk() async {
        let yes = FakeMicrophone(current: .undetermined, answer: true)
        #expect(await SessionMaker { FakeSession(.match(ritual)) }.listener(yes).listen() == .matched(ritual))
        #expect(yes.asked.withLock { $0 } == 1)

        let no = FakeMicrophone(current: .undetermined, answer: false)
        let maker = SessionMaker { FakeSession(.match(ritual)) }
        #expect(await maker.listener(no).listen() == .denied)
        #expect(maker.count == 0)
    }

    @Test("Cancelling (Stop, or the sheet closing) returns cancelled at once and stops the session")
    func cancelled() async throws {
        let maker = SessionMaker { FakeSession(nil) }
        let listener = maker.listener(FakeMicrophone(current: .allowed), limit: .seconds(30))
        let task = Task { await listener.listen() }
        for _ in 0..<100 where maker.count == 0 { try await Task.sleep(for: .milliseconds(10)) }
        let started = ContinuousClock.now
        task.cancel()
        #expect(await task.value == .cancelled)
        #expect(ContinuousClock.now - started < .seconds(2))
        #expect((maker.first as? FakeSession)?.wasCancelled == true)
    }

    @Test("Cancelled while a hung session ignores it still returns")
    func cancelledHung() async throws {
        let maker = SessionMaker { HungSession() }
        let listener = maker.listener(FakeMicrophone(current: .allowed), limit: .seconds(30))
        let task = Task { await listener.listen() }
        for _ in 0..<100 where maker.count == 0 { try await Task.sleep(for: .milliseconds(10)) }
        task.cancel()
        #expect(await task.value == .cancelled)
    }

    @Test("URL errors that mean no internet read as offline, here or underneath")
    func offlineErrors() {
        let offline = URLError(.notConnectedToInternet)
        #expect(SongListener.isOffline(offline))
        let wrapped = NSError(domain: "com.apple.ShazamKit", code: 202, userInfo: [NSUnderlyingErrorKey: offline as NSError])
        #expect(SongListener.isOffline(wrapped))
        #expect(!SongListener.isOffline(NSError(domain: "com.apple.ShazamKit", code: 202)))
        #expect(!SongListener.isOffline(URLError(.badURL)))
    }
}
