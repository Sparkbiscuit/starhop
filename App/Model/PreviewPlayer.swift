import AVFoundation
import Foundation
import Observation
import StarhopCore

/// Plays 30-second Apple previews, one at a time (docs/design/m0-screens.md, Preview playback).
///
/// One `AVPlayer`. Starting a song stops the last one; nothing autoplays, and nothing is cached or written
/// to disk (docs/spec/legal.md): the audio streams, and a refreshed preview URL lives in memory only. On
/// iOS the audio session is `.playback` and a preview pauses on an interruption or when the headphones go.
/// A load that fails is retried once with a fresh URL from the iTunes lookup API, since preview URLs
/// rotate, then fails.
@Observable @MainActor
final class PreviewPlayer {
    enum Failure: Sendable, Hashable {
        /// The preview didn't load: "Preview didn't load."
        case unavailable
        /// No connection: "You're offline. Previews need a connection."
        case offline
    }

    enum State: Sendable, Hashable {
        case idle
        case loading(songID: String)
        case playing(songID: String)
        case paused(songID: String)
        case failed(songID: String, Failure)

        var songID: String? {
            switch self {
            case .idle: nil
            case let .loading(id), let .playing(id), let .paused(id), let .failed(id, _): id
            }
        }
    }

    private(set) var state: State = .idle
    /// The song the player holds, for the bar. Kept after the preview ends so it can play again.
    private(set) var song: Song?
    /// How far through the preview, 0 to 1.
    private(set) var progress: Double = 0

    /// True while a preview is loaded: the player bar shows only then.
    var isLoaded: Bool { song != nil }

    /// Silences the player without changing anything on screen (the debug harness's `-StarhopMute`, so
    /// screenshots of a playing preview make no sound).
    var isMuted: Bool {
        get { player.isMuted }
        set { player.isMuted = newValue }
    }

    @ObservationIgnored private let player = AVPlayer()
    @ObservationIgnored private var statusObservation: NSKeyValueObservation?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var sessionObservers: [any NSObjectProtocol] = []
    /// Preview URLs fetched again this run, by song ID. Memory only.
    @ObservationIgnored private var refreshedURLs: [String: URL] = [:]
    /// Bumped on every load, so a late callback from an old item is ignored.
    @ObservationIgnored private var generation = 0

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 10), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time) }
        }
        observeAudioSession()
    }

    // MARK: - Asking

    func state(for songID: String) -> State? {
        state.songID == songID ? state : nil
    }

    func isPlaying(_ songID: String) -> Bool {
        state == .playing(songID: songID)
    }

    func isLoading(_ songID: String) -> Bool {
        state == .loading(songID: songID)
    }

    // MARK: - Commands

    /// Play, pause or resume `song`, or retry it after a failure. Another song stops the current one.
    func toggle(_ song: Song) {
        guard state.songID == song.id else {
            play(song)
            return
        }
        switch state {
        case .playing: pause()
        case .paused: resume()
        case .loading: stop()
        case .failed, .idle: play(song)
        }
    }

    /// Toggles whatever the player holds.
    func toggleCurrent() {
        if let song { toggle(song) }
    }

    func play(_ song: Song) {
        stopPlayback()
        self.song = song
        progress = 0
        let url = refreshedURLs[song.id] ?? song.previewURL.flatMap(URL.init(string:))
        guard let url else {
            state = .failed(songID: song.id, .unavailable)
            return
        }
        state = .loading(songID: song.id)
        load(url, for: song, retrying: false)
    }

    func pause() {
        guard case let .playing(id) = state else { return }
        player.pause()
        state = .paused(songID: id)
    }

    func resume() {
        guard case let .paused(id) = state else { return }
        activateSession()
        player.play()
        state = .playing(songID: id)
    }

    /// Stops and lets go of the preview: the bar goes away.
    func stop() {
        stopPlayback()
        song = nil
        progress = 0
        state = .idle
    }

    // MARK: - Loading

    private func stopPlayback() {
        generation += 1
        player.pause()
        statusObservation = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        player.replaceCurrentItem(with: nil)
    }

    private func load(_ url: URL, for song: Song, retrying: Bool) {
        generation += 1
        let token = generation
        let item = AVPlayerItem(url: url)
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            let status = item.status
            let error = item.error
            Task { @MainActor in
                self?.statusChanged(status, error: error, token: token, song: song, retrying: retrying)
            }
        }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.finished(token: token) }
        }
        player.replaceCurrentItem(with: item)
        activateSession()
        player.play()
    }

    private func statusChanged(_ status: AVPlayerItem.Status, error: (any Error)?, token: Int, song: Song, retrying: Bool) {
        guard token == generation else { return }
        switch status {
        case .readyToPlay:
            if case .loading = state {
                state = .playing(songID: song.id)
            }
        case .failed:
            if Self.isOffline(error) {
                state = .failed(songID: song.id, .offline)
            } else if !retrying, let catalogID = song.appleMusicId, !catalogID.isEmpty {
                Task { await refetch(song, catalogID: catalogID, token: token) }
            } else {
                state = .failed(songID: song.id, .unavailable)
            }
        default:
            break
        }
    }

    private func refetch(_ song: Song, catalogID: String, token: Int) async {
        let fresh = await Self.lookUpPreviewURL(catalogID: catalogID)
        guard token == generation else { return }
        guard let fresh else {
            state = .failed(songID: song.id, .unavailable)
            return
        }
        refreshedURLs[song.id] = fresh
        load(fresh, for: song, retrying: true)
    }

    private func finished(token: Int) {
        guard token == generation, let id = state.songID else { return }
        player.seek(to: .zero)
        progress = 0
        state = .paused(songID: id)
    }

    private func tick(_ time: CMTime) {
        guard case .playing = state, let duration = player.currentItem?.duration,
              duration.isNumeric, duration.seconds > 0 else { return }
        progress = min(max(time.seconds / duration.seconds, 0), 1)
    }

    private static func isOffline(_ error: (any Error)?) -> Bool {
        guard let error = error as NSError? else { return false }
        let offline: Set<Int> = [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed]
        if error.domain == NSURLErrorDomain, offline.contains(error.code) { return true }
        if let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError {
            return underlying.domain == NSURLErrorDomain && offline.contains(underlying.code)
        }
        return false
    }

    /// The song's current preview URL from the iTunes lookup API, by catalog ID. An ephemeral session, so
    /// nothing is cached.
    @concurrent
    private nonisolated static func lookUpPreviewURL(catalogID: String) async -> URL? {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")
        components?.queryItems = [URLQueryItem(name: "id", value: catalogID), URLQueryItem(name: "entity", value: "song")]
        guard let url = components?.url else { return nil }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        struct Lookup: Decodable {
            struct Result: Decodable { let previewUrl: String? }
            let results: [Result]
        }
        guard let (data, _) = try? await session.data(from: url),
              let lookup = try? JSONDecoder().decode(Lookup.self, from: data),
              let text = lookup.results.lazy.compactMap(\.previewUrl).first else { return nil }
        return URL(string: text)
    }

    // MARK: - Audio session

    private func activateSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
        #endif
    }

    private func observeAudioSession() {
        #if os(iOS)
        let center = NotificationCenter.default
        sessionObservers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let began = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init(rawValue:)) == .began
            MainActor.assumeIsolated { if began { self?.pause() } }
        })
        sessionObservers.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
                .flatMap(AVAudioSession.RouteChangeReason.init(rawValue:))
            MainActor.assumeIsolated { if reason == .oldDeviceUnavailable { self?.pause() } }
        })
        #endif
    }
}
