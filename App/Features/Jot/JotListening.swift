import Foundation
import StarhopCore
import StarhopSources

/// Listen in Jot (docs/design/listen.md): the listener the sheet uses, and the song a match becomes.
/// ShazamKit on a device; with `-StarhopListen` (Debug builds), canned answers, since the simulator has no
/// microphone.
@MainActor
enum JotListening {
    /// Whether this device can listen: iPhone and iPad always; a Mac only with a microphone (looked for
    /// once a launch).
    static let isAvailable: Bool = {
        #if DEBUG
        if DebugListen.script != nil { return true }
        #endif
        return SystemMicrophone.hasMicrophone
    }()

    /// A listener for one Listen. `library` lets the debug harness answer with a library song by title.
    static func listener(library: [Song]) -> SongListener {
        #if DEBUG
        if let script = DebugListen.script { return script.listener(library: library) }
        #endif
        return SongListener(microphone: SystemMicrophone()) { ShazamSession() }
    }

    /// The song a match is: the library's, the catalog's, or Shazam's own words.
    static func resolve(_ match: HeardMatch, library: [Song], appleMusic: AppleMusic) async -> HeardSong {
        await HeardSongResolver.resolve(match, library: library, catalog: Catalog(music: appleMusic))
    }

    /// Apple Music, as the resolver asks it: by ID, then as an import resolves a note.
    private struct Catalog: HeardSongCatalog {
        let music: AppleMusic

        func song(appleMusicID: String) async -> CatalogCandidate? {
            await music.lookUp(ids: [appleMusicID]).found.first
        }

        func resolve(_ reference: ParsedNotes.Reference, isrc: String?) async -> CatalogResolution {
            await music.resolve(reference, isrc: isrc)
        }
    }

    /// "Heard Nov 18": the note a heard pair saves with when none is typed (the date is the party).
    static func heardNote(on date: Date = Date()) -> String {
        String(localized: .listenHeardNote(date.formatted(.dateTime.month(.abbreviated).day())))
    }
}

#if DEBUG
/// `-StarhopListen match:<title>[,<title>...]|nomatch|offline|denied|same` (docs/design/listen.md, What the
/// gate checks): every Listen gets a canned answer after `-StarhopListenDelay` seconds (1.5 by default).
/// - `match:Ritual,Saving Up`: the first Listen names the library's first song whose title contains
///   "Ritual" (with its Apple Music ID and ISRC, as Shazam would), the second "Saving Up", and any after
///   that the last one. A title the library hasn't is named as it's written, with no IDs.
/// - `same`: every Listen names the same song (the `match:` title's, else the library's first by title),
///   so Into hears what From holds.
/// - `nomatch`, `offline`: Shazam's answers. `denied`: the microphone is refused, so nothing listens.
struct DebugListen: Sendable {
    enum Mode: Sendable {
        case match([String])
        case same
        case noMatch
        case offline
        case denied
    }

    let mode: Mode
    let delay: Duration

    static let script: DebugListen? = {
        guard let value = DebugFlags.string("StarhopListen") else { return nil }
        let delay = Duration.milliseconds(Int((DebugFlags.double("StarhopListenDelay") ?? 1.5) * 1000))
        let lowered = value.lowercased()
        let mode: Mode
        if lowered.hasPrefix("match:") {
            mode = .match(value.dropFirst(6).split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) })
        } else {
            switch lowered {
            case "same": mode = .same
            case "nomatch": mode = .noMatch
            case "offline": mode = .offline
            case "denied": mode = .denied
            default: return nil
            }
        }
        return DebugListen(mode: mode, delay: delay)
    }()

    /// How many Listens have been answered in this launch.
    @MainActor private static var count = 0

    @MainActor
    func listener(library: [Song]) -> SongListener {
        let answer: ListeningSessionResult
        switch mode {
        case let .match(titles):
            let title = titles.isEmpty ? "" : titles[min(Self.count, titles.count - 1)]
            answer = .match(Self.heard(title, in: library))
        case .same:
            let first = library.filter { !$0.isDeleted }.sorted { $0.title < $1.title }.first
            answer = .match(Self.heard(first?.title ?? "Ritual", in: library))
        case .noMatch:
            answer = .noMatch
        case .offline:
            answer = .offline
        case .denied:
            answer = .noMatch
        }
        Self.count += 1
        let microphone = CannedMicrophone(allowed: !(mode.isDenied))
        let delay = delay
        return SongListener(microphone: microphone) { CannedSession(answer: answer, delay: delay) }
    }

    /// What Shazam would say for the library's song with that title: its words and IDs.
    private static func heard(_ title: String, in library: [Song]) -> HeardMatch {
        let needle = title.lowercased()
        guard let song = library.first(where: { !$0.isDeleted && $0.title.lowercased().contains(needle) }) else {
            return HeardMatch(title: title, artist: "")
        }
        return HeardMatch(
            title: song.title, artist: song.artist, appleMusicID: song.appleMusicId, isrc: song.isrc,
            appleMusicURL: song.url.flatMap(URL.init(string:))
                ?? song.appleMusicId.flatMap { URL(string: "https://music.apple.com/us/song/\($0)") },
            frequencySkew: 0.02, confidence: 0.9
        )
    }
}

private extension DebugListen.Mode {
    var isDenied: Bool {
        if case .denied = self { true } else { false }
    }
}

/// A session that answers after a delay. Listen stops waiting for it when cancelled, and its sleep ends
/// with the task that records.
private final class CannedSession: ListeningSession {
    let answer: ListeningSessionResult
    let delay: Duration

    init(answer: ListeningSessionResult, delay: Duration) {
        self.answer = answer
        self.delay = delay
    }

    func result() async -> ListeningSessionResult {
        do {
            try await Task.sleep(for: delay)
            return answer
        } catch {
            return .failed
        }
    }

    func cancel() {}
}

private struct CannedMicrophone: MicrophonePermission {
    let allowed: Bool
    func status() -> MicrophoneStatus { allowed ? .allowed : .denied }
    func request() async -> Bool { allowed }
}
#endif
