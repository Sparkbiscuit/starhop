import CoreSpotlight
import Foundation
import GRDB
import os
import StarhopCore
import StarhopStore
import UniformTypeIdentifiers

/// Songs and transitions in Spotlight (docs/plans/sprint-2026-11-17.md, item D): type "Ritual" on the Home
/// Screen and the song is there, with the links it's in; a tap opens the song's page or the transition
/// (`StarhopLink`, which `RootView` follows).
///
/// - **What.** Each live song (its title and artists, as cards show them, with the album as a keyword) and
///   each live transition (both titles; its notes, or the two artists when it has none). Nothing else, and
///   nothing leaves the device: Core Spotlight's index is on this device, and no item is marked for public
///   indexing.
/// - **In step.** It watches the database, as `LibraryModel` does, so an import, an edit, a delete or an
///   undo in any window reaches Spotlight within a moment. Each change sends only what changed, and
///   deletes what went.
/// - **At launch.** The index keeps a fingerprint of what it holds (its client state). When that matches
///   the library, nothing is sent; otherwise the songs and transitions are indexed again from scratch, so
///   anything removed while the app wasn't looking goes too.
///
/// One per app, shared by every window; `start()` is idempotent. Debug builds with `-StarhopScratch` leave
/// Spotlight alone: the Mac's Debug build shares it with the TestFlight app, as it shares the container.
@MainActor
final class SpotlightIndexer {
    private let library: LibraryModel
    private var watcher: Task<Void, Never>?

    init(library: LibraryModel) {
        self.library = library
    }

    func start() {
        // Never the sample sky's library (App/Sample/SampleSky.swift): only the person's is ever given here.
        guard watcher == nil, !library.isSample, CSSearchableIndex.isIndexingAvailable() else { return }
        #if DEBUG
        if DebugFlags.isScratch { return }
        #endif
        watcher = Task(priority: .utility) { [library] in
            await library.open()
            guard let database = library.database else { return }
            await SpotlightWriter().follow(database)
        }
    }
}

/// One Spotlight item, as plain values worked out from the library.
struct SpotlightEntry: Hashable, Sendable {
    /// The item's identifier: its link's URL.
    let id: String
    let domain: String
    let title: String
    let detail: String
    let keywords: [String]
}

/// Owns the index and every call to it, one at a time.
actor SpotlightWriter {
    static let songDomain = "song"
    static let transitionDomain = "transition"
    /// Bumped whenever what an entry says changes, so every device indexes again once.
    static let format = 1

    private let index = CSSearchableIndex(name: "com.christoforakis.starhop.library")
    /// What Spotlight holds, by identifier, once the first pass is done.
    private var indexed: [String: SpotlightEntry]?
    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "spotlight")

    func follow(_ database: StarhopDatabase) async {
        let values = ValueObservation
            .tracking { db in
                (songs: try SongRepository.songs(db, order: .title), transitions: try TransitionRepository.all(db))
            }
            .map { fetched in Self.entries(songs: fetched.songs, transitions: fetched.transitions) }
            .removeDuplicates()
            .values(in: database.reader, bufferingPolicy: .bufferingNewest(1))
        do {
            for try await entries in values {
                await apply(entries)
            }
        } catch {
            Self.log.error("Spotlight stopped following the library: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Sending

    private func apply(_ entries: [SpotlightEntry]) async {
        let current = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let state = Self.fingerprint(entries)
        do {
            if let indexed {
                let changed = entries.filter { indexed[$0.id] != $0 }
                let gone = indexed.keys.filter { current[$0] == nil }
                guard !changed.isEmpty || !gone.isEmpty else { return }
                try await batch(state) {
                    if !changed.isEmpty { $0.indexSearchableItems(changed.map(Self.item), completionHandler: nil) }
                    if !gone.isEmpty { $0.deleteSearchableItems(withIdentifiers: Array(gone), completionHandler: nil) }
                }
                Self.log.info("Spotlight: \(changed.count) sent, \(gone.count) removed")
            } else if try await lastState() == state {
                Self.log.info("Spotlight already holds the library's \(entries.count) items")
            } else {
                try await deleteAll()
                try await batch(state) {
                    if !entries.isEmpty { $0.indexSearchableItems(entries.map(Self.item), completionHandler: nil) }
                }
                Self.log.info("Spotlight: indexed \(entries.count) items from scratch")
            }
            indexed = current
        } catch {
            // The next change starts from scratch, and so does the next launch (the state wasn't saved).
            indexed = nil
            Self.log.error("Spotlight indexing failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Runs `body`'s index calls as one batch, then saves `state` with it.
    private func batch(_ state: Data, _ body: (CSSearchableIndex) -> Void) async throws {
        index.beginBatch()
        body(index)
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            index.endBatch(withClientState: state) { @Sendable error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    private func deleteAll() async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            index.deleteSearchableItems(withDomainIdentifiers: [Self.songDomain, Self.transitionDomain]) { @Sendable error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            }
        }
    }

    /// The state the last batch saved, or nil (a new index, or one Spotlight has reset).
    private func lastState() async throws -> Data? {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data?, any Error>) in
            index.fetchLastClientState { @Sendable state, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: state) }
            }
        }
    }

    // MARK: - Entries

    private static func item(_ entry: SpotlightEntry) -> CSSearchableItem {
        let attributes = CSSearchableItemAttributeSet(contentType: .content)
        attributes.title = entry.title
        attributes.displayName = entry.title
        attributes.contentDescription = entry.detail
        attributes.keywords = entry.keywords
        let item = CSSearchableItem(uniqueIdentifier: entry.id, domainIdentifier: entry.domain, attributeSet: attributes)
        // Items otherwise expire after a month; these last as long as they're in the library.
        item.expirationDate = .distantFuture
        return item
    }

    /// Every song and transition, in identifier order, so the same library always reads the same.
    nonisolated static func entries(songs: [Song], transitions: [StarhopCore.Transition]) -> [SpotlightEntry] {
        let songsByID = Dictionary(songs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var entries = songs.map { song in
            let names = DisplayTitle.split(song)
            return SpotlightEntry(
                id: StarhopLink.song(song.id).url.absoluteString, domain: songDomain,
                title: names.title, detail: names.artists,
                keywords: keywords([song.title, song.artist, song.album])
            )
        }
        for transition in transitions {
            guard let from = songsByID[transition.from], let to = songsByID[transition.to] else { continue }
            let first = DisplayTitle.split(from), second = DisplayTitle.split(to)
            let title: String, artists: String
            if transition.kind == .mashup {
                title = String(localized: .spotlightMashup(first.title, second.title))
                artists = String(localized: .spotlightMashup(first.artists, second.artists))
            } else {
                title = String(localized: .spotlightTransition(first.title, second.title))
                artists = String(localized: .spotlightTransition(first.artists, second.artists))
            }
            let notes = transition.notes.trimmingCharacters(in: .whitespacesAndNewlines)
            entries.append(SpotlightEntry(
                id: StarhopLink.transition(transition.id).url.absoluteString, domain: transitionDomain,
                title: title, detail: notes.isEmpty ? artists : notes,
                keywords: keywords([from.title, from.artist, to.title, to.artist])
            ))
        }
        return entries.sorted { $0.id < $1.id }
    }

    private nonisolated static func keywords(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// A short digest of everything the entries say (under Core Spotlight's 250 bytes of client state).
    private nonisolated static func fingerprint(_ entries: [SpotlightEntry]) -> Data {
        var text = "format \(format)\n"
        for entry in entries {
            text += [entry.id, entry.domain, entry.title, entry.detail, entry.keywords.joined(separator: "\u{1F}")]
                .joined(separator: "\u{1E}") + "\n"
        }
        return Data(SHA256.hexDigest(text).utf8)
    }
}
