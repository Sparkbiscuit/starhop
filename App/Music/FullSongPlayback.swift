import Foundation
import MusicKit

/// The full-song side of `PreviewPlayer` (docs/spec/sources.md, "Full songs"): whole songs from Apple Music for
/// someone whose subscription can play the catalog, through MusicKit's `ApplicationMusicPlayer`, on iPhone,
/// iPad and the Mac (the player is there from macOS 14).
///
/// The player asks this for four things: whether the person can play catalog songs, to start one (at a time
/// into it, for a transition's cue), to pause, resume, seek and stop it, and, on each tick, what it's doing.
/// It never queues more than the one song, never crossfades (docs/spec/design.md: listening is single-song
/// only) and never repeats. Nothing is written to disk: MusicKit streams, as the previews do.
///
/// Any of these can throw or never answer; `PreviewPlayer` times each out and falls back to the preview.
@MainActor
protocol FullSongBackend: AnyObject {
    /// Whether Starhop may use Apple Music at all (the person said yes). Checked on every play, cheaply, so a
    /// yes given later (Add from Apple Music asks) brings full songs in without a relaunch.
    var isAllowed: Bool { get }
    /// Whether this person can play catalog songs right now: allowed Apple Music and subscribed. Nil when it
    /// couldn't be found out (no answer, an error), which counts as no for now and is asked again later.
    func canPlayCatalogContent() async -> Bool?
    /// Loads the catalog song and plays it from `start` seconds (the start when nil). Returns the song's
    /// length in seconds when the catalog gives one.
    func start(catalogID: String, at start: TimeInterval?) async throws -> TimeInterval?
    func pause()
    func resume() async throws
    /// Stops and lets go of the song.
    func stop()
    func seek(to seconds: TimeInterval)
    /// What the player is doing now, read on each tick of the bar.
    func snapshot() -> FullSongSnapshot
}

/// The full-song player at one moment.
struct FullSongSnapshot: Sendable, Hashable {
    enum Status: Sendable, Hashable {
        case playing
        case paused
        /// Stopped, or at the end of the song.
        case stopped
        /// A call or another app took the audio.
        case interrupted
    }

    var status: Status
    /// Seconds into the song.
    var time: TimeInterval
}

enum FullSongError: Error, Sendable {
    /// The catalog has no song with that ID (or not in this storefront).
    case notInCatalog
}

// MARK: - MusicKit

/// The real thing: `ApplicationMusicPlayer.shared`, the app's own MusicKit player (not the Music app's, which
/// Jot reads for "now playing" and this never touches).
@MainActor
final class MusicKitFullSongs: FullSongBackend {
    private var player: ApplicationMusicPlayer { ApplicationMusicPlayer.shared }
    /// Counts the songs `start` has been asked for. A load that finishes after a newer one began leaves the
    /// shared player to the newer one.
    private var loads = 0

    var isAllowed: Bool {
        MusicAuthorization.currentStatus == .authorized
    }

    func canPlayCatalogContent() async -> Bool? {
        guard MusicAuthorization.currentStatus == .authorized else { return false }
        return await MusicKitPlayback.canPlayCatalogContent()
    }

    func start(catalogID: String, at start: TimeInterval?) async throws -> TimeInterval? {
        loads += 1
        let load = loads
        let song = try await MusicKitPlayback.catalogSong(id: catalogID)
        // Given up on (a newer song, a stop, the player's time-out): don't hand the shared player a queue
        // nobody wants.
        try Task.checkCancellation()
        guard load == loads else { throw CancellationError() }
        let begin = start.flatMap { $0 > 0.5 ? $0 : nil }
        let player = player
        player.queue = ApplicationMusicPlayer.Queue([MusicPlayer.Queue.Entry(song, startTime: begin)])
        player.state.repeatMode = MusicPlayer.RepeatMode.none
        player.state.shuffleMode = MusicPlayer.ShuffleMode.off
        #if os(iOS)
        player.transition = .none
        #endif
        try await MusicKitPlayback.prepareToPlay()
        try abandonIfStale(load)
        try await MusicKitPlayback.play()
        try abandonIfStale(load)
        // The entry's start time should do it; if MusicKit began at the top anyway, jump to the cue.
        if let begin, abs(player.playbackTime - begin) > 3 {
            player.playbackTime = begin
        }
        return song.duration
    }

    /// After each wait: a newer load owns the player now, so leave it be; a load given up on with none newer
    /// (the preview took over, or the bar was closed) mustn't start playing late, so stop it.
    private func abandonIfStale(_ load: Int) throws {
        guard load == loads else { throw CancellationError() }
        if Task.isCancelled {
            player.stop()
            throw CancellationError()
        }
    }

    func pause() {
        player.pause()
    }

    func resume() async throws {
        let load = loads
        try await MusicKitPlayback.play()
        // Given up on while MusicKit was answering (the player's time-out, or the preview took over): a newer
        // song owns the player now, so leave it be; with none newer, nobody wants this one, so stop it.
        guard load == loads else { throw CancellationError() }
        if Task.isCancelled {
            player.stop()
            throw CancellationError()
        }
    }

    func stop() {
        player.stop()
    }

    func seek(to seconds: TimeInterval) {
        player.playbackTime = max(0, seconds)
    }

    func snapshot() -> FullSongSnapshot {
        let status: FullSongSnapshot.Status = switch player.state.playbackStatus {
        case .playing, .seekingForward, .seekingBackward: .playing
        case .paused: .paused
        case .interrupted: .interrupted
        case .stopped: .stopped
        @unknown default: .stopped
        }
        return FullSongSnapshot(status: status, time: player.playbackTime)
    }
}

/// MusicKit's waits, off the main actor, returning only Sendable values. The shared player's own `async`
/// calls go through here too, since the player isn't Sendable and can't be handed across from the main actor.
enum MusicKitPlayback {
    @concurrent
    static func prepareToPlay() async throws {
        try await ApplicationMusicPlayer.shared.prepareToPlay()
    }

    @concurrent
    static func play() async throws {
        try await ApplicationMusicPlayer.shared.play()
    }

    @concurrent
    static func canPlayCatalogContent() async -> Bool? {
        do {
            return try await MusicSubscription.current.canPlayCatalogContent
        } catch {
            return nil
        }
    }

    /// Whether the person's library takes new playlists (Sync Library is on). Nil when it couldn't be found out.
    @concurrent
    static func hasCloudLibraryEnabled() async -> Bool? {
        do {
            return try await MusicSubscription.current.hasCloudLibraryEnabled
        } catch {
            return nil
        }
    }

    @concurrent
    static func catalogSong(id: String) async throws -> MusicKit.Song {
        let request = MusicCatalogResourceRequest<MusicKit.Song>(matching: \.id, equalTo: MusicItemID(id))
        guard let song = try await request.response().items.first else { throw FullSongError.notInCatalog }
        return song
    }
}

// MARK: - Debug

#if DEBUG
/// `-StarhopFakeFullSongs play|hang|fail|stall|late` (App/Debug/DebugLaunch.swift): a subscriber's player with no audio,
/// for shots of the bar and for trying the fallback on a simulator, which can't play catalog songs.
/// - `play`: starts after 0.4s and runs a clock over the song's length (3:34 when it has none).
/// - `hang`: never answers, so the player's time-out falls back to the preview.
/// - `fail`: throws after 0.3s, so the player falls back at once.
/// - `stall`: says yes after 0.4s and never plays, as MusicKit did on phones (stopped at 0:00), so the player
///   waits a few seconds and falls back.
/// - `late`: says yes and doesn't play until asked again; that ask plays after 1s but answers only 2s after
///   that, and stops the song if it was cancelled meanwhile, as `MusicKitFullSongs.resume` does. The song
///   must keep playing.
@MainActor
final class FakeFullSongs: FullSongBackend {
    enum Mode: String, Sendable {
        case play
        case hang
        case fail
        case stall
        case late
    }

    let mode: Mode
    /// The lengths `start` reports, by catalog ID: the library's own, so the bar's times read true.
    var lengths: [String: TimeInterval] = [:]
    private var status: FullSongSnapshot.Status = .stopped
    private var length: TimeInterval = 214
    /// Seconds in when the clock last stopped or jumped, and when it started running again.
    private var base: TimeInterval = 0
    private var runningSince: Date?

    init(mode: Mode) {
        self.mode = mode
    }

    var isAllowed: Bool {
        true
    }

    func canPlayCatalogContent() async -> Bool? {
        true
    }

    func start(catalogID: String, at start: TimeInterval?) async throws -> TimeInterval? {
        switch mode {
        case .hang:
            // Like a call that never comes back: it ignores being cancelled, and gives up after a minute.
            let until = Date().addingTimeInterval(60)
            while Date() < until { try? await Task.sleep(for: .milliseconds(500)) }
            throw CancellationError()
        case .fail:
            try await Task.sleep(for: .milliseconds(300))
            throw FullSongError.notInCatalog
        case .play:
            try await Task.sleep(for: .milliseconds(400))
            try Task.checkCancellation()
            length = lengths[catalogID] ?? 214
            base = min(max(0, start ?? 0), length)
            runningSince = Date()
            status = .playing
            return length
        case .stall, .late:
            try await Task.sleep(for: .milliseconds(400))
            try Task.checkCancellation()
            length = lengths[catalogID] ?? 214
            base = 0
            runningSince = nil
            status = .stopped
            return length
        }
    }

    func pause() {
        base = currentTime
        runningSince = nil
        status = .paused
    }

    func resume() async throws {
        // A stalled player stays stalled however often it's asked.
        if mode == .stall { return }
        if mode == .late {
            // MusicKit's waits don't stop for a cancel.
            await Task.detached { try? await Task.sleep(for: .seconds(1)) }.value
            runningSince = Date()
            status = .playing
            await Task.detached { try? await Task.sleep(for: .seconds(2)) }.value
            if Task.isCancelled {
                stop()
                throw CancellationError()
            }
            return
        }
        runningSince = Date()
        status = .playing
    }

    func stop() {
        base = 0
        runningSince = nil
        status = .stopped
    }

    func seek(to seconds: TimeInterval) {
        base = min(max(0, seconds), length)
        if runningSince != nil { runningSince = Date() }
    }

    func snapshot() -> FullSongSnapshot {
        let time = currentTime
        if status == .playing, time >= length {
            // The end of the song, as MusicKit leaves it: stopped at the top.
            stop()
            return FullSongSnapshot(status: .stopped, time: 0)
        }
        return FullSongSnapshot(status: status, time: time)
    }

    private var currentTime: TimeInterval {
        guard let runningSince else { return base }
        return min(base + Date().timeIntervalSince(runningSince), length)
    }
}
#endif
