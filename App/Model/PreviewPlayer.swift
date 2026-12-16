import AVFoundation
import Foundation
import Observation
import os
import StarhopCore

/// Plays one song at a time (docs/design/m0-screens.md, Preview playback): the whole song from Apple Music for
/// a subscriber (docs/spec/sources.md, "Full songs"), else its 30-second Apple preview. Every view plays
/// through this one player; the name is from when it only played previews.
///
/// - **Which.** A song with a catalog ID plays in full when Starhop may use Apple Music and the person's
///   subscription can play the catalog (`FullSongBackend`, MusicKit's `ApplicationMusicPlayer`). Otherwise,
///   and whenever MusicKit refuses, throws, doesn't answer in time, or says yes and never plays (checked for
///   a few seconds after it answers), it plays the preview, quietly: the bar shows a full song only once it's
///   playing, so a fallback changes nothing on screen. `-StarhopPreviewsOnly`
///   turns full songs off; `-StarhopFakeFullSongs` stands in a subscriber's player with no audio (Debug).
/// - **Rules.** Starting a song stops the last one; nothing autoplays; nothing is cached or written to disk
///   (docs/spec/legal.md): both stream, and a refreshed preview URL lives in memory only. One song, no
///   crossfade (docs/spec/design.md).
/// - **Previews.** One `AVPlayer`. On iOS the audio session is `.playback`, and a preview pauses on an
///   interruption or when the headphones go. A load that fails is retried once with a fresh URL from the
///   iTunes lookup API, since preview URLs rotate, then fails.
/// - **Full songs** can start at a time (`play(_:from:)`, a transition's cue) and seek. A tick reads
///   MusicKit's player four times a second while one plays (once a second while paused), so a pause or play
///   from the Lock Screen shows here too.
@Observable @MainActor
final class PreviewPlayer {
    enum Failure: Sendable, Hashable {
        /// The preview didn't load: "Preview didn't load."
        case unavailable
        /// No connection: "You're offline."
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

    /// What the player holds.
    enum Kind: Sendable, Hashable {
        case preview
        /// The whole song, from Apple Music.
        case fullSong
    }

    /// Whether this person gets whole songs.
    enum FullSongAccess: Sendable, Hashable {
        /// Not found out yet (or MusicKit didn't answer): the next play asks.
        case unknown
        case available
        /// Not allowed Apple Music, not subscribed, or turned off.
        case unavailable
    }

    private(set) var state: State = .idle
    /// The song the player holds, for the bar. Kept after it ends so it can play again.
    private(set) var song: Song?
    /// How far through, 0 to 1.
    private(set) var progress: Double = 0
    /// A preview, or a full song once it has started playing (a full song still loading is `.preview`).
    private(set) var kind: Kind = .preview
    /// Seconds into a full song.
    private(set) var elapsed: TimeInterval = 0
    /// A full song's length in seconds; 0 when it isn't known.
    private(set) var duration: TimeInterval = 0
    private(set) var fullSongAccess: FullSongAccess = .unknown

    /// True while a song is loaded: the player bar shows only then.
    var isLoaded: Bool { song != nil }

    /// Whole songs play for this person.
    var playsFullSongs: Bool { fullSongAccess == .available }

    /// Silences previews without changing anything on screen (the debug harness's `-StarhopMute`, so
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
    /// Bumped on every load and stop, so a late callback from an old one is ignored.
    @ObservationIgnored private var generation = 0

    /// Full songs: nil when they're off.
    @ObservationIgnored private let fullSongs: (any FullSongBackend)?
    @ObservationIgnored private var fullSongTask: Task<Void, Never>?
    @ObservationIgnored private var tickTask: Task<Void, Never>?
    /// A full song is being asked for: the bar still shows the preview's look.
    @ObservationIgnored private var isLoadingFullSong = false
    /// After a pause, play or seek, MusicKit's player takes a moment to say so; until then the tick doesn't
    /// follow it.
    @ObservationIgnored private var holdUntil = Date.distantPast
    /// The full song played to its end, so playing it again loads it afresh.
    @ObservationIgnored private var reachedEnd = false
    @ObservationIgnored private var accessCheck: Task<Bool, Never>?
    @ObservationIgnored private var accessCheckedAt: Date?
    /// The last check was made with Apple Music allowed (a no from before it was allowed is asked again).
    @ObservationIgnored private var accessCheckedAllowed = false

    /// How long a full song may take to start, from the tap (the subscription check included), before the
    /// preview plays instead.
    static let fullSongStartLimit: Duration = .seconds(8)
    /// The least the start itself gets, however long the check took.
    static let fullSongStartFloor: Duration = .seconds(3)
    /// How long the subscription check may take.
    static let accessCheckLimit: Duration = .seconds(4)
    /// How long a full song may take to resume before it's loaded again.
    static let resumeLimit: Duration = .seconds(6)
    /// How old a subscription answer may be before a play asks again (in the background when it was yes).
    static let accessLifetime: TimeInterval = 600
    /// How long MusicKit's player may take to say it's playing once `start` has answered, before the preview
    /// plays instead.
    static let fullSongConfirmLimit: Duration = .seconds(4)
    /// How far into that wait a play that hasn't taken is asked once more.
    static let fullSongRetryAfter: Duration = .milliseconds(1500)

    static let log = Logger(subsystem: "com.christoforakis.starhop", category: "playback")

    /// The app's player: MusicKit's full songs, unless the debug flags say otherwise.
    convenience init() {
        self.init(fullSongs: Self.defaultFullSongs())
    }

    init(fullSongs: (any FullSongBackend)?) {
        self.fullSongs = fullSongs
        if fullSongs == nil { fullSongAccess = .unavailable }
        player.automaticallyWaitsToMinimizeStalling = true
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(value: 1, timescale: 10), queue: .main
        ) { [weak self] time in
            MainActor.assumeIsolated { self?.tick(time) }
        }
        observeAudioSession()
        // Found out after launch has settled, so the first play knows. Only for someone who has allowed
        // Apple Music: nothing here asks them.
        if let fullSongs, fullSongs.isAllowed {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                _ = await self?.refreshFullSongAccess()
            }
        }
    }

    private static func defaultFullSongs() -> (any FullSongBackend)? {
        #if DEBUG
        if DebugFlags.bool("StarhopPreviewsOnly") { return nil }
        if let mode = DebugFlags.string("StarhopFakeFullSongs").flatMap({ FakeFullSongs.Mode(rawValue: $0.lowercased()) }) {
            return FakeFullSongs(mode: mode)
        }
        #endif
        return MusicKitFullSongs()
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

    /// Whether `song` can play here: it has a preview, or whole songs play and it's in the catalog.
    func canPlay(_ song: Song) -> Bool {
        song.hasPreview || (playsFullSongs && Self.catalogID(of: song) != nil)
    }

    /// Whether `song` plays (or would play) in full, for the words on its buttons.
    func playsInFull(_ song: Song) -> Bool {
        if song.id == self.song?.id, state.songID != nil {
            return kind == .fullSong || isLoadingFullSong
        }
        return playsFullSongs && Self.catalogID(of: song) != nil
    }

    /// What a play button for `song` says: "Play" or "Pause" for a whole song, "Play Preview" or "Pause
    /// Preview" for a preview.
    func toggleLabel(for song: Song, playing: Bool) -> LocalizedStringResource {
        if playsInFull(song) {
            playing ? .commandPause : .commandPlay
        } else {
            playing ? .commandPausePreview : .commandPlayPreview
        }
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

    /// Plays `song` from the top, or from `start` seconds in when it plays in full (a transition's cue). A
    /// preview always plays from its own start: it's 30 seconds from somewhere in the song, so a cue doesn't
    /// land in it.
    func play(_ song: Song, from start: TimeInterval? = nil) {
        stopPlayback()
        self.song = song
        progress = 0
        elapsed = 0
        duration = Double(max(0, song.durationMs ?? 0)) / 1000
        state = .loading(songID: song.id)
        if let fullSongs, let catalogID = Self.catalogID(of: song), mayTryFullSong(fullSongs) {
            startFullSong(song, catalogID: catalogID, at: start, backend: fullSongs)
        } else {
            startPreview(song)
        }
    }

    func pause() {
        guard case let .playing(id) = state else { return }
        if kind == .fullSong {
            fullSongs?.pause()
            holdUntil = Date().addingTimeInterval(1)
        } else {
            player.pause()
        }
        state = .paused(songID: id)
    }

    func resume() {
        guard case let .paused(id) = state, let song else { return }
        guard kind == .fullSong, let fullSongs else {
            activateSession()
            player.play()
            state = .playing(songID: id)
            return
        }
        // Played to the end: MusicKit's queue is spent, so load the song again from the top. Stopped from
        // somewhere else: load it again where it was.
        if reachedEnd {
            play(song)
            return
        }
        if fullSongs.snapshot().status == .stopped {
            play(song, from: elapsed)
            return
        }
        activateSession()
        state = .playing(songID: id)
        holdUntil = Date().addingTimeInterval(2)
        let token = generation
        let from = elapsed
        Task { [weak self] in
            let outcome = await Deadline.value(within: Self.resumeLimit) { () -> Bool in
                do {
                    try await fullSongs.resume()
                    return true
                } catch {
                    return false
                }
            }
            // Refused or no answer: load it again where it was (which falls back to the preview if need be).
            guard let self, token == self.generation, outcome != true else { return }
            self.play(song, from: from)
        }
    }

    /// Moves a full song to `seconds` in. Previews don't seek.
    func seek(to seconds: TimeInterval) {
        guard kind == .fullSong, let fullSongs else { return }
        let target = duration > 0 ? min(max(0, seconds), max(0, duration - 0.5)) : max(0, seconds)
        fullSongs.seek(to: target)
        elapsed = target
        progress = duration > 0 ? target / duration : 0
        reachedEnd = false
        holdUntil = Date().addingTimeInterval(1)
    }

    /// Stops and lets go of the song: the bar goes away.
    func stop() {
        stopPlayback()
        song = nil
        progress = 0
        elapsed = 0
        duration = 0
        state = .idle
    }

    // MARK: - Full songs

    /// Finds out (again) whether whole songs play for this person, within `accessCheckLimit`. A check already
    /// running is shared.
    @discardableResult
    func refreshFullSongAccess() async -> Bool {
        guard let fullSongs else { return false }
        guard fullSongs.isAllowed else {
            fullSongAccess = .unavailable
            accessCheckedAllowed = false
            accessCheckedAt = Date()
            return false
        }
        if let accessCheck { return await accessCheck.value }
        let check = Task { [weak self] () -> Bool in
            let answer = await Deadline.value(within: Self.accessCheckLimit) { await fullSongs.canPlayCatalogContent() } ?? nil
            guard let self else { return false }
            self.accessCheck = nil
            self.accessCheckedAt = Date()
            self.accessCheckedAllowed = true
            switch answer {
            case true?: self.fullSongAccess = .available
            case false?: self.fullSongAccess = .unavailable
            // No answer: a yes from before stands; otherwise ask again on the next play.
            case nil: if self.fullSongAccess != .available { self.fullSongAccess = .unknown }
            }
            return self.fullSongAccess == .available
        }
        accessCheck = check
        return await check.value
    }

    /// Whether a play should try the full song: whole songs are known to play, or it isn't known yet. A yes
    /// that's getting old is checked again in the background; a no from before Apple Music was allowed, or an
    /// old one, is asked again as part of the play.
    private func mayTryFullSong(_ backend: any FullSongBackend) -> Bool {
        guard backend.isAllowed else {
            fullSongAccess = .unavailable
            accessCheckedAllowed = false
            return false
        }
        let isOld = accessCheckedAt.map { Date().timeIntervalSince($0) > Self.accessLifetime } ?? true
        switch fullSongAccess {
        case .available:
            if isOld, accessCheck == nil { Task { await refreshFullSongAccess() } }
            return true
        case .unknown:
            return true
        case .unavailable:
            return !accessCheckedAllowed || isOld
        }
    }

    private func startFullSong(_ song: Song, catalogID: String, at start: TimeInterval?, backend: any FullSongBackend) {
        let token = generation
        let deadline = ContinuousClock.now + Self.fullSongStartLimit
        isLoadingFullSong = true
        fullSongTask = Task { [weak self] in
            guard let self else { return }
            if self.fullSongAccess != .available {
                let allowed = await self.refreshFullSongAccess()
                guard token == self.generation else { return }
                guard allowed else { return self.fallBack(to: song, token: token) }
            }
            #if DEBUG
            (backend as? FakeFullSongs)?.lengths[catalogID] = song.durationMs.map { Double($0) / 1000 }
            #endif
            // As a preview does: `.playback`, so the Ring/Silent switch doesn't silence it.
            self.activateSession()
            let budget = max(Self.fullSongStartFloor, deadline - ContinuousClock.now)
            let outcome = await Deadline.value(within: budget) { () -> Result<TimeInterval?, any Error> in
                do {
                    return .success(try await backend.start(catalogID: catalogID, at: start))
                } catch {
                    return .failure(error)
                }
            }
            guard token == self.generation else { return }
            switch outcome {
            case let .success(length)?:
                // MusicKit said yes. It can say yes and never play, so the bar waits to see it playing.
                let playing = await self.confirmPlaying(backend, token: token)
                guard token == self.generation else { return }
                guard playing else {
                    let seen = backend.snapshot()
                    Self.log.error("MusicKit started the song but it never played (status \(String(describing: seen.status), privacy: .public), \(seen.time, privacy: .public) s in); playing the preview")
                    self.fallBack(to: song, token: token)
                    return
                }
                self.fullSongStarted(song, length: length, start: start, token: token)
            case let .failure(error)?:
                Self.log.error("MusicKit couldn't start the song (\(String(describing: error), privacy: .public)); playing the preview")
                self.fallBack(to: song, token: token)
            case nil:
                Self.log.error("MusicKit didn't answer in time; playing the preview")
                self.fallBack(to: song, token: token)
            }
        }
    }

    /// After MusicKit says it started a song: waits for its player to say it's playing. A play that hasn't
    /// taken after `fullSongRetryAfter` is asked once more. False when it still isn't playing after
    /// `fullSongConfirmLimit` (or the song was given up on), which sends the song to its preview.
    ///
    /// The second ask isn't waited on, and isn't cancelled while the song is still wanted: its answer can
    /// come after the song is already playing, and a cancelled ask stops the player when it answers
    /// (`MusicKitFullSongs.resume`), which would leave the song at 0:00 again. Only a song given up on
    /// (the preview takes over, or another song or a stop) cancels it.
    private func confirmPlaying(_ backend: any FullSongBackend, token: Int) async -> Bool {
        let begun = ContinuousClock.now
        var askAgain: Task<Void, Never>?
        var playing = false
        defer {
            if !playing { askAgain?.cancel() }
        }
        while token == generation, !Task.isCancelled {
            if backend.snapshot().status == .playing {
                playing = true
                if askAgain != nil {
                    Self.log.info("A whole song played once asked a second time")
                }
                return true
            }
            let waited = ContinuousClock.now - begun
            if waited >= Self.fullSongConfirmLimit { return false }
            if askAgain == nil, waited >= Self.fullSongRetryAfter {
                Self.log.info("A whole song wasn't playing 1.5 s after MusicKit's yes (status \(String(describing: backend.snapshot().status), privacy: .public)); asking it to play again")
                askAgain = Task { @MainActor in
                    do {
                        try await backend.resume()
                    } catch {
                        Self.log.info("The second ask to play didn't take (\(String(describing: error), privacy: .public))")
                    }
                }
            }
            try? await Task.sleep(for: .milliseconds(150))
        }
        return false
    }

    private func fullSongStarted(_ song: Song, length: TimeInterval?, start: TimeInterval?, token: Int) {
        isLoadingFullSong = false
        kind = .fullSong
        reachedEnd = false
        if let length, length > 0 { duration = length }
        elapsed = start.map { duration > 0 ? min(max(0, $0), duration) : max(0, $0) } ?? 0
        progress = duration > 0 ? elapsed / duration : 0
        holdUntil = Date().addingTimeInterval(1)
        state = .playing(songID: song.id)
        startTicking(token: token)
    }

    private func fallBack(to song: Song, token: Int) {
        guard token == generation else { return }
        fullSongTask?.cancel()
        fullSongTask = nil
        fullSongs?.stop()
        isLoadingFullSong = false
        startPreview(song)
    }

    private func startTicking(token: Int) {
        tickTask?.cancel()
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, token == self.generation else { return }
                self.tickFullSong()
                let interval: Duration = self.state == .playing(songID: self.song?.id ?? "") ? .milliseconds(250) : .seconds(1)
                try? await Task.sleep(for: interval)
            }
        }
    }

    /// Follows MusicKit's player: the time, the end of the song, and a pause or play from somewhere else (the
    /// Lock Screen, Control Center, a call).
    private func tickFullSong() {
        guard kind == .fullSong, let fullSongs, let id = song?.id else { return }
        let now = fullSongs.snapshot()
        let settled = Date() >= holdUntil
        // Within a few seconds of the end on the last tick: a stop or pause now is the song ending.
        let wasNearEnd = duration > 0 && elapsed >= duration - 3
        if settled {
            elapsed = duration > 0 ? min(max(0, now.time), duration) : max(0, now.time)
            progress = duration > 0 ? elapsed / duration : 0
        }
        guard settled else { return }
        switch (state, now.status) {
        case (.playing, .stopped) where wasNearEnd, (.playing, .paused) where wasNearEnd && now.time < 1:
            // The end of the song: back to the top, paused, as a preview ends.
            reachedEnd = true
            elapsed = 0
            progress = 0
            state = .paused(songID: id)
        case (.playing, .stopped), (.playing, .paused), (.playing, .interrupted):
            // Stopped or paused from outside (Control Center, a call): paused where it is.
            Self.log.info("MusicKit's player went \(String(describing: now.status), privacy: .public) at \(now.time, privacy: .public) s; the bar shows paused")
            state = .paused(songID: id)
        case (.paused, .playing):
            state = .playing(songID: id)
        default:
            break
        }
    }

    // MARK: - Previews

    private func startPreview(_ song: Song) {
        kind = .preview
        let url = refreshedURLs[song.id] ?? song.previewURL.flatMap(URL.init(string:))
        guard let url else {
            state = .failed(songID: song.id, .unavailable)
            return
        }
        state = .loading(songID: song.id)
        load(url, for: song, retrying: false)
    }

    private func stopPlayback() {
        generation += 1
        fullSongTask?.cancel()
        fullSongTask = nil
        tickTask?.cancel()
        tickTask = nil
        // Only when a full song was in play: someone who never gets them never wakes MusicKit's player.
        if kind == .fullSong || isLoadingFullSong { fullSongs?.stop() }
        isLoadingFullSong = false
        kind = .preview
        reachedEnd = false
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
        guard kind == .preview, case .playing = state, let duration = player.currentItem?.duration,
              duration.isNumeric, duration.seconds > 0 else { return }
        progress = min(max(time.seconds / duration.seconds, 0), 1)
    }

    private static func catalogID(of song: Song) -> String? {
        guard let id = song.appleMusicId?.trimmingCharacters(in: .whitespaces), !id.isEmpty else { return nil }
        return id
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

    /// The audio session was interrupted. A preview pauses. A whole song is left to MusicKit, which runs its
    /// own session, pauses itself for a real interruption (a call, another app) and shows it through the tick.
    /// Activating our session just before MusicKit starts raises a false one (Open Radar 28431676), and
    /// pausing on it left every whole song stopped at 0:00.
    private func pauseForInterruption() {
        if kind == .fullSong || isLoadingFullSong {
            Self.log.info("An audio interruption began during a whole song; MusicKit handles it")
            return
        }
        pause()
    }

    private func observeAudioSession() {
        #if os(iOS)
        let center = NotificationCenter.default
        sessionObservers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            let began = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                .flatMap(AVAudioSession.InterruptionType.init(rawValue:)) == .began
            let reason = (note.userInfo?[AVAudioSessionInterruptionReasonKey] as? UInt).map(String.init) ?? "none"
            MainActor.assumeIsolated {
                Self.log.info("Audio session interruption \(began ? "began" : "ended", privacy: .public) (reason \(reason, privacy: .public))")
                if began { self?.pauseForInterruption() }
            }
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

/// An answer within a time limit, for calls that may never come back (MusicKit's, on a bad connection).
@MainActor
enum Deadline {
    /// What `operation` returns, or nil when it hasn't answered within `limit` or the caller is cancelled.
    /// The operation is cancelled then; if it ignores that, it runs on and its late answer is dropped.
    static func value<T: Sendable>(
        within limit: Duration, of operation: @escaping @MainActor @Sendable () async -> T
    ) async -> T? {
        let gate = Gate()
        let work = Task { @MainActor in await operation() }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
                let timer = Task { @MainActor in
                    try? await Task.sleep(for: limit)
                    if gate.close() {
                        work.cancel()
                        continuation.resume(returning: nil)
                    }
                }
                Task { @MainActor in
                    let value = await work.value
                    timer.cancel()
                    if gate.close() { continuation.resume(returning: value) }
                }
                gate.onCancel = {
                    if gate.close() {
                        work.cancel()
                        continuation.resume(returning: nil)
                    }
                }
                if gate.isCancelled { gate.onCancel?() }
            }
        } onCancel: {
            Task { @MainActor in
                gate.isCancelled = true
                gate.onCancel?()
            }
        }
    }

    /// Lets exactly one of the answer, the time-out and a cancel through.
    @MainActor
    private final class Gate {
        private var isOpen = true
        var isCancelled = false
        var onCancel: (() -> Void)?

        func close() -> Bool {
            defer { isOpen = false }
            return isOpen
        }
    }
}
