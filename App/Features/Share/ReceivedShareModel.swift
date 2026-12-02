import Foundation
import Observation
import StarhopCore

/// What the shared sheet knows about a shared set or path (docs/design/share-links.md, In the app): how each of
/// its songs matched, and what Add writes.
///
/// Matching goes as Paste Notes' does: the library first, by Apple Music ID and then by title and artist
/// (`NoteMatching`), so songs the person has don't wait on Apple Music; then Apple Music, by the link's ID
/// and then by title and artist (`AppleMusic.resolve`). A song nobody found comes in as typed.
@MainActor @Observable
final class ReceivedShareModel {
    enum Match: Hashable {
        /// The library has it.
        case inLibrary(Song)
        /// Apple Music has it and the library doesn't: it comes in as an Apple Music add does, with the link's
        /// key and BPM, and the catalog fills the rest (artwork, a preview, the analysis).
        case new(CatalogCandidate)
        /// Neither: it comes in as typed, with the link's key and BPM, as Paste Notes' Keep as Typed.
        case notInCatalog
    }

    let selection: SharedSelection
    /// Each song's title and artists as rows show them (a featured credit on the artist line).
    let display: [DisplayTitle.Parts]
    /// How each song matched, by its place in the link. A song with none is still being matched.
    private(set) var matches: [Int: Match] = [:]

    init(selection: SharedSelection) {
        self.selection = selection
        display = selection.songs.map { DisplayTitle.cached(title: $0.title, artist: $0.artist) }
    }

    var total: Int { selection.songs.count }
    var matchedCount: Int { matches.count }
    var isMatching: Bool { matches.count < total }

    // MARK: - Matching

    /// Matches every song: the library at once, then Apple Music for the rest, each answer landing as it
    /// comes. Call it again (a new task) to start over, as when the library changes before Add.
    func match(music: AppleMusic, librarySongs: [Song]) async {
        matches = [:]
        let shared = selection.songs
        let references = shared.enumerated().map { index, song in
            let query = [song.title, song.artist].filter { !$0.isEmpty }.joined(separator: " ")
            return ParsedNotes.Reference(
                id: String(index), raw: query, query: query, titleHint: song.title,
                artistHint: song.artist.isEmpty ? nil : song.artist, note: 0, line: index
            )
        }
        let local = await Self.matchLibrary(shared, references: references, songs: librarySongs)
        guard !Task.isCancelled else { return }
        for (index, song) in local { matches[index] = .inLibrary(song) }
        let membership = LibraryMembership(songs: librarySongs)
        func found(_ candidate: CatalogCandidate) -> Match {
            membership.song(for: candidate).map(Match.inLibrary) ?? .new(candidate)
        }

        // By the link's Apple Music ID.
        var rest = shared.indices.filter { local[$0] == nil }
        var unanswered: Set<String> = []
        let ids = rest.compactMap { shared[$0].appleMusicID }
        #if DEBUG
        // The demo store, or a link `-StarhopOpenShare` made up, asks no catalog: a song whose link carries an ID
        // is found as the link has it and one without isn't, so the sheet's New rows show with no network.
        if DebugFlags.isDemoStore || SharedLinkDebug.isMadeUp {
            for index in rest {
                matches[index] = shared[index].appleMusicID == nil ? .notInCatalog : found(Self.candidate(from: shared[index]))
            }
            return
        }
        #endif
        if !ids.isEmpty, !rest.isEmpty {
            let lookup = await music.lookUp(ids: ids)
            guard !Task.isCancelled else { return }
            let byID = Dictionary(lookup.found.map { ($0.appleMusicId, $0) }, uniquingKeysWith: { first, _ in first })
            unanswered = Set(lookup.failedIDs)
            rest = rest.filter { index in
                guard let id = shared[index].appleMusicID, let candidate = byID[id] else { return true }
                matches[index] = found(candidate)
                return false
            }
        }

        // By title and artist, as Paste Notes asks.
        guard !rest.isEmpty else { return }
        let asking = rest
        let failed = unanswered
        await music.resolve(asking.map { references[$0] }, artistFallback: false) { [weak self] position, resolution in
            guard let self, !Task.isCancelled else { return }
            let index = asking[position]
            let song = shared[index]
            if let candidate = resolution.choice, resolution.confidence == .exact, !resolution.didFail {
                matches[index] = found(candidate)
            } else if let id = song.appleMusicID, resolution.didFail || failed.contains(id) {
                // Apple Music couldn't be asked: the link's own ID stands, and the catalog fills the song in later.
                matches[index] = found(Self.candidate(from: song))
            } else {
                matches[index] = .notInCatalog
            }
        }
        guard !Task.isCancelled else { return }
        // A batch that stopped early leaves its songs to come in as typed.
        for index in asking where matches[index] == nil { matches[index] = .notInCatalog }
    }

    /// The library's songs for each shared song: by Apple Music ID (or the exact title and artist, as
    /// `LibraryMembership` matches), else the song Paste Notes would match the title and artist to.
    @concurrent
    private nonisolated static func matchLibrary(
        _ shared: [SharedSelection.Song], references: [ParsedNotes.Reference], songs: [Song]
    ) async -> [Int: Song] {
        let membership = LibraryMembership(songs: songs)
        let matching = NoteMatching(librarySongs: songs)
        var found: [Int: Song] = [:]
        for (index, song) in shared.enumerated() {
            let candidate = CatalogCandidate(appleMusicId: song.appleMusicID ?? "", title: song.title, artist: song.artist)
            found[index] = membership.song(for: candidate) ?? matching.libraryMatch(for: references[index]).song
        }
        return found
    }

    /// A catalog song as the link has it, for when the catalog itself can't be asked.
    private static func candidate(from song: SharedSelection.Song) -> CatalogCandidate {
        CatalogCandidate(appleMusicId: song.appleMusicID ?? "", title: song.title, artist: song.artist)
    }

    // MARK: - What Add writes

    /// What Add writes, from the matches as they stand.
    struct Plan {
        /// Songs new to the library, once each.
        var songs: [Song] = []
        /// Each shared song's ID: a library song's, or one of `songs`'.
        var order: [String] = []
        var newSongs: Int { songs.count }
        /// The links between songs that aren't saved yet: what comes in as ideas.
        var newTransitions = 0
    }

    /// The plan, or nil while songs are still matching. A song shared twice comes in once; a link the library
    /// has saved already isn't counted.
    func plan(library: LibraryModel, at date: Date = Date()) -> Plan? {
        guard !isMatching else { return nil }
        var plan = Plan()
        var planned: [String: Song] = [:]
        for (index, song) in selection.songs.enumerated() {
            switch matches[index] {
            case let .inLibrary(found)?:
                plan.order.append(found.id)
            case let .new(candidate)?:
                let key = "am:" + candidate.appleMusicId + "|" + candidate.title + "|" + candidate.artist
                let landed = planned[key] ?? Self.newSong(song, candidate: candidate, at: date)
                if planned[key] == nil {
                    planned[key] = landed
                    plan.songs.append(landed)
                }
                plan.order.append(landed.id)
            case .notInCatalog?, nil:
                let key = "typed|" + song.title + "|" + song.artist
                let landed = planned[key] ?? Self.newSong(song, candidate: nil, at: date)
                if planned[key] == nil {
                    planned[key] = landed
                    plan.songs.append(landed)
                }
                plan.order.append(landed.id)
            }
        }
        var counted: Set<String> = []
        let fresh = Set(plan.songs.map(\.id))
        for link in selection.links {
            let from = plan.order[link.from], to = plan.order[link.to]
            guard from != to else { continue }
            let id = TransitionID.make(from: from, to: to, kind: .transition)
            guard counted.insert(id).inserted else { continue }
            if fresh.contains(from) || fresh.contains(to) || library.transition(id) == nil { plan.newTransitions += 1 }
        }
        return plan
    }

    /// A shared song as it comes in: the catalog's song with the link's key and BPM, or one typed from the
    /// link. The key and BPM are the sender's, kept as the source `shared` (tier 3), so the person's own
    /// analysis replaces them.
    private static func newSong(_ shared: SharedSelection.Song, candidate: CatalogCandidate?, at date: Date) -> Song {
        let origin = SongOrigin(kind: .share, confidence: candidate == nil ? .check : .exact)
        var song: Song
        if let candidate {
            song = Song(candidate: candidate, origin: origin, at: date)
        } else {
            song = Song(id: SongID.local(), title: shared.title, artist: shared.artist, origin: origin, addedAt: date)
        }
        if let bpm = shared.bpm {
            song.bpm = ResolvedValue(value: bpm, source: .shared, confidence: 0.5, date: date)
        }
        if let key = shared.musicalKey {
            song.key = ResolvedValue(value: key, source: .shared, confidence: 0.5, date: date)
        }
        return song
    }
}
