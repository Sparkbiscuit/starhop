import Foundation
import Synchronization

/// What Shazam named, kept as Starhop uses it (docs/research/platform-facts.md, 4). Every field ShazamKit
/// gives is optional, so expect gaps: a match can come with no Apple Music ID, no ISRC, or neither.
public struct HeardMatch: Sendable, Hashable {
    public var title: String
    public var artist: String
    /// The Apple Music catalog ID, when the song is on Apple Music.
    public var appleMusicID: String?
    public var isrc: String?
    /// The song's page in Apple Music: what the "Apple Music" link opens (DPLA 3.3.6(E)).
    public var appleMusicURL: URL?
    /// Shazam's cover art, a fixed size (not a `{w}x{h}` template).
    public var artworkURL: URL?
    public var shazamID: String?
    /// How far the playback was pitched from the recording, as a fraction (0.05 is 5% fast). DJs pitch.
    public var frequencySkew: Float
    /// ShazamKit's confidence, 0 to 1, when it gives one.
    public var confidence: Float?

    public init(
        title: String,
        artist: String,
        appleMusicID: String? = nil,
        isrc: String? = nil,
        appleMusicURL: URL? = nil,
        artworkURL: URL? = nil,
        shazamID: String? = nil,
        frequencySkew: Float = 0,
        confidence: Float? = nil
    ) {
        self.title = title
        self.artist = artist
        self.appleMusicID = appleMusicID.flatMap { $0.isEmpty ? nil : $0 }
        self.isrc = isrc.flatMap { $0.isEmpty ? nil : $0 }
        self.appleMusicURL = appleMusicURL
        self.artworkURL = artworkURL
        self.shazamID = shazamID
        self.frequencySkew = frequencySkew
        self.confidence = confidence
    }
}

/// One recording session's answer: what `SHManagedSession.result()` says, reduced.
public enum ListeningSessionResult: Sendable, Hashable {
    case match(HeardMatch)
    /// Shazam heard it and found nothing.
    case noMatch
    /// Shazam couldn't be asked: no internet.
    case offline
    /// Anything else went wrong (an audio error, a failed attempt).
    case failed
}

/// A recogniser that records and matches by itself: `ShazamSession` (SHManagedSession), or a fake in tests
/// and the debug harness.
public protocol ListeningSession: AnyObject, Sendable {
    /// Records until it has an answer. Returns soon after `cancel()`.
    func result() async -> ListeningSessionResult
    /// Stops recording. Safe to call more than once, before or after an answer.
    func cancel()
}

/// The microphone's permission, as the system keeps it.
public enum MicrophoneStatus: Sendable, Hashable {
    /// Not asked yet: asking shows the system's prompt.
    case undetermined
    case allowed
    /// Refused, or restricted. Only Settings can change it.
    case denied
}

/// The microphone's permission: `SystemMicrophone`, or a fake.
public protocol MicrophonePermission: Sendable {
    func status() -> MicrophoneStatus
    /// Shows the system's prompt (only when undetermined) and says whether listening may go ahead.
    func request() async -> Bool
}

/// How one Listen ended.
public enum ListenOutcome: Sendable, Hashable {
    case matched(HeardMatch)
    /// Nothing named in time, or Shazam found nothing. DJ edits and pitched mixes often don't match.
    case noMatch
    /// Shazam needs the internet and couldn't reach it.
    case offline
    /// The microphone isn't allowed. Nothing listened.
    case denied
    /// Stopped by the person (Stop, or the sheet closing). Nothing to say.
    case cancelled
}

/// Listen (docs/design/listen.md): asks for the microphone if it must, records with a session until it
/// names the song, and gives up after `timeLimit` (20 seconds; ShazamKit usually answers in 3 to 10). The
/// session stops recording the moment there's an answer of any kind, or the task listening is cancelled.
///
/// The race doesn't wait for the session to notice it was cancelled: a session that hangs past its time
/// limit can't hold Listen up (docs/lessons.md, the MusicKit hang).
public struct SongListener: Sendable {
    public static let defaultTimeLimit: Duration = .seconds(20)

    public var timeLimit: Duration
    private let microphone: any MicrophonePermission
    private let makeSession: @Sendable () -> any ListeningSession

    public init(
        timeLimit: Duration = Self.defaultTimeLimit,
        microphone: any MicrophonePermission,
        makeSession: @escaping @Sendable () -> any ListeningSession
    ) {
        self.timeLimit = timeLimit
        self.microphone = microphone
        self.makeSession = makeSession
    }

    /// Whether Listen would be refused without asking: the person said no before.
    public var isDenied: Bool {
        microphone.status() == .denied
    }

    /// Listens once. Cancelling the calling task stops the session and returns `.cancelled`.
    public func listen() async -> ListenOutcome {
        switch microphone.status() {
        case .allowed:
            break
        case .denied:
            return .denied
        case .undetermined:
            guard await microphone.request() else { return .denied }
        }
        if Task.isCancelled { return .cancelled }

        let session = makeSession()
        let answer = FirstAnswer<ListenOutcome>()
        let limit = timeLimit
        let recording = Task {
            answer.give(Self.outcome(of: await session.result()))
        }
        let timer = Task {
            try? await Task.sleep(for: limit)
            if !Task.isCancelled { answer.give(.noMatch) }
        }
        let outcome = await withTaskCancellationHandler {
            await answer.value()
        } onCancel: {
            answer.give(.cancelled)
        }
        timer.cancel()
        recording.cancel()
        session.cancel()
        return outcome
    }

    static func outcome(of result: ListeningSessionResult) -> ListenOutcome {
        switch result {
        case let .match(match): .matched(match)
        case .noMatch, .failed: .noMatch
        case .offline: .offline
        }
    }

    /// Whether an error from ShazamKit means it couldn't reach the internet: a URL error that says so, here
    /// or anywhere down its underlying errors.
    public static func isOffline(_ error: any Error) -> Bool {
        var current: NSError? = error as NSError
        var depth = 0
        while let nsError = current, depth < 8 {
            if nsError.domain == NSURLErrorDomain, offlineCodes.contains(nsError.code) { return true }
            current = nsError.userInfo[NSUnderlyingErrorKey] as? NSError
            depth += 1
        }
        return false
    }

    private static let offlineCodes: Set<Int> = [
        NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorCannotFindHost,
        NSURLErrorCannotConnectToHost, NSURLErrorTimedOut, NSURLErrorDataNotAllowed,
        NSURLErrorInternationalRoamingOff, NSURLErrorDNSLookupFailed,
    ]
}

/// The first of several answers, whoever gives it first; the rest are dropped. `value()` returns it, at once
/// if it's already in.
final class FirstAnswer<Value: Sendable>: Sendable {
    private struct State {
        var value: Value?
        var waiting: CheckedContinuation<Value, Never>?
    }

    private let state = Mutex(State())

    func give(_ value: Value) {
        let waiting: CheckedContinuation<Value, Never>? = state.withLock { state in
            guard state.value == nil else { return nil }
            state.value = value
            defer { state.waiting = nil }
            return state.waiting
        }
        waiting?.resume(returning: value)
    }

    func value() async -> Value {
        await withCheckedContinuation { continuation in
            let ready: Value? = state.withLock { state in
                if let value = state.value { return value }
                state.waiting = continuation
                return nil
            }
            if let ready { continuation.resume(returning: ready) }
        }
    }
}
