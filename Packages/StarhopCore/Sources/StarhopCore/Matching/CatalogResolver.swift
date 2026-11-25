import Foundation

/// Where catalog songs come from: Apple Music through MusicKit, or the public iTunes Search API. The
/// resolver asks it for songs and knows nothing else about it, so tests answer with a fake.
public protocol CatalogSource: Sendable {
    /// Songs matching free text, best first, at most `limit`.
    func search(_ term: String, limit: Int) async throws -> [CatalogCandidate]

    /// The catalog songs with this ISRC (a song can have several, one per release).
    func songs(isrc: String) async throws -> [CatalogCandidate]

    /// Songs by the artist named `phrase`, newest first. The public search index lags new releases, but an
    /// artist's own list doesn't; a source whose search is up to date answers with none.
    func songs(byArtist phrase: String) async throws -> [CatalogCandidate]
}

/// What looking a note up in the catalog came to (the web's `Resolution`, less the screen's own state).
public struct CatalogResolution: Sendable, Hashable {
    /// The note that was looked up.
    public var reference: ParsedNotes.Reference
    /// The song it is. Nil when nothing in the catalog fits (the note is an idea, or a placeholder song that
    /// keeps a chain whole), when the note names an artist rather than a song, or when the lookup failed.
    public var choice: CatalogCandidate?
    /// How sure `choice` is. Nil exactly when there's no choice.
    public var confidence: SongOrigin.MatchConfidence?
    /// The best few, best first, the choice among them (up to `maxAlternatives`). What a song page offers
    /// when the match needs a look; kept even when there's no choice, so the DJ can pick one.
    public var alternatives: [CatalogCandidate]
    /// The artist, when the note names an artist rather than a song ("Ikkimel").
    public var artist: String?
    /// True when the catalog couldn't be asked (no connection, a busy service), so nothing was decided.
    public var didFail: Bool
    /// Why a `.check` choice needs a look (`CatalogMatcher.doubt(of:query:)`), for the words "Check this one"
    /// may one day carry. Nil unless `confidence` is `.check`; nothing shows it yet.
    public var doubt: CatalogMatcher.Doubt?

    /// The most alternatives a resolution keeps: the web's eight.
    public static let maxAlternatives = 8

    public init(
        reference: ParsedNotes.Reference,
        choice: CatalogCandidate? = nil,
        confidence: SongOrigin.MatchConfidence? = nil,
        alternatives: [CatalogCandidate] = [],
        artist: String? = nil,
        didFail: Bool = false,
        doubt: CatalogMatcher.Doubt? = nil
    ) {
        self.reference = reference
        self.choice = choice
        self.confidence = choice == nil ? nil : confidence
        self.alternatives = Array(alternatives.prefix(Self.maxAlternatives))
        self.artist = artist
        self.didFail = didFail
        self.doubt = self.confidence == .check ? doubt : nil
    }

    public var isResolved: Bool {
        choice != nil
    }

    /// The origin a song made from this resolution records: the note, how sure the match was, and the
    /// alternatives. Anything short of exact, a placeholder included, is "check", as in the web.
    public func origin(kind: SongOrigin.Kind = .notes, label: String? = nil) -> SongOrigin {
        SongOrigin(
            kind: kind,
            label: label,
            raw: reference.raw,
            confidence: confidence == .exact ? .exact : .check,
            alternatives: alternatives
        )
    }
}

/// Looks a note up in the catalog: the web's `resolve.ts`.
///
/// With an ISRC it asks for that first, and takes the song if there is one. Otherwise it searches the note's
/// text and ranks what comes back (`CatalogMatcher`). A weak top match (under 0.8) sends it to the source's
/// list of songs by an artist the note names, since the public search lags new releases; those songs are
/// ranked with the search's. Then:
/// - a clear winner is `.exact`, a doubtful one `.check`,
/// - nothing, or only poor candidates, leaves no choice,
/// - a note that's an artist's name (not a song) leaves no choice and names the artist.
public struct CatalogResolver: Sendable {
    public let source: any CatalogSource

    /// How many results a search asks for.
    public static let searchLimit = 15

    /// A top score under this looks for the artist's songs, too.
    static let artistLookupBelow = 0.8

    public init(source: any CatalogSource) {
        self.source = source
    }

    /// Resolves one note. Never throws: a failed lookup is `didFail`. `artistFallback` is whether a weak match
    /// also looks through the songs of the artist the note names, which is up to four more requests: a big
    /// batch leaves it out, since the public search answers about 20 requests a minute.
    public func resolve(
        _ reference: ParsedNotes.Reference, isrc: String? = nil, artistFallback: Bool = true
    ) async -> CatalogResolution {
        if let found = await resolution(byISRC: isrc, for: reference) { return found }
        let results: [CatalogCandidate]
        do {
            results = try await source.search(reference.query, limit: Self.searchLimit)
        } catch {
            return CatalogResolution(reference: reference, didFail: true)
        }
        let hints = CatalogMatcher.Hints(reference)
        var ranked = CatalogMatcher.rank(reference.query, results, hints: hints)
        if artistFallback, (ranked.first?.score ?? 0) < Self.artistLookupBelow, !Task.isCancelled {
            let more = await self.artistFallback(for: reference)
            if !more.isEmpty { ranked = CatalogMatcher.rank(reference.query, more + results, hints: hints) }
        }
        let confidence = CatalogMatcher.confidence(of: ranked, query: reference.query)
        let artist = confidence == .exact ? nil : CatalogMatcher.artistName(inQuery: reference.query, among: results)
        let isUnresolved = artist != nil || confidence == nil
        return CatalogResolution(
            reference: reference,
            choice: isUnresolved ? nil : ranked.first?.candidate,
            confidence: isUnresolved ? nil : confidence,
            alternatives: ranked.prefix(CatalogResolution.maxAlternatives).map(\.candidate),
            artist: artist,
            doubt: CatalogMatcher.doubt(of: ranked, query: reference.query)
        )
    }

    /// The longest one lookup may take before it's given up on as failed. A lookup waits its turn at the rate
    /// limit, so this is well over a quiet lookup's time (a second or two) and a busy one's (a few requests at
    /// about one every three seconds, shared by three), and it stops a request that never answers from holding
    /// the queue: each of the three at a time that hung was one fewer, and three held everything.
    public static let lookupTimeLimit: Duration = .seconds(60)

    /// Resolves every note, three at a time (as the web does, to stay under the public search's rate limit),
    /// calling `onUpdate` with each one's index in `references` as it's done. Stops starting new ones when
    /// the task is cancelled. `isrcs`, when given, holds an ISRC (or nil) for each reference, by index: a
    /// CSV row or a file's tag, looked up first.
    ///
    /// - A lookup that takes longer than `timeLimit` is reported as failed (`didFail`) and the next goes on.
    /// - `stopAfterFailures`: after this many lookups in a row fail (the service is busy or down: each of a
    ///   150-row batch would otherwise wait out the service's whole cooldown ladder, two minutes apiece), no
    ///   more are started, and the ones never asked are left unreported for the caller to deal with. Nil
    ///   asks them all.
    /// - `artistFallback` is as for the one-note `resolve`.
    public func resolve(
        _ references: [ParsedNotes.Reference],
        isrcs: [String?] = [],
        concurrency: Int = 3,
        timeLimit: Duration = CatalogResolver.lookupTimeLimit,
        stopAfterFailures: Int? = nil,
        artistFallback: Bool = true,
        onUpdate: @escaping @Sendable (Int, CatalogResolution) async -> Void
    ) async {
        let streak = FailureStreak(limit: stopAfterFailures)
        await withTaskGroup(of: Void.self) { group in
            var next = 0
            func startNext() {
                guard next < references.count, !Task.isCancelled, !streak.isTripped else { return }
                let index = next
                next += 1
                let isrc = index < isrcs.count ? isrcs[index] : nil
                let reference = references[index]
                group.addTask {
                    let answered = await TimeLimit.run(timeLimit) {
                        await resolve(reference, isrc: isrc, artistFallback: artistFallback)
                    }
                    let resolution = answered ?? CatalogResolution(reference: reference, didFail: true)
                    streak.record(failed: resolution.didFail)
                    await onUpdate(index, resolution)
                }
            }
            for _ in 0..<max(1, concurrency) { startNext() }
            while await group.next() != nil { startNext() }
        }
    }

    /// Lookups that failed in a row, and whether that's enough to stop asking.
    private final class FailureStreak: @unchecked Sendable {
        private let lock = NSLock()
        private let limit: Int?
        private var failures = 0

        init(limit: Int?) {
            self.limit = limit
        }

        var isTripped: Bool {
            lock.withLock { limit.map { failures >= $0 } ?? false }
        }

        func record(failed: Bool) {
            lock.withLock { failures = failed ? failures + 1 : 0 }
        }
    }

    // MARK: - Steps

    /// The song with this ISRC, when the source has one: an exact match with the catalog's versions of the
    /// recording as the alternatives.
    private func resolution(byISRC isrc: String?, for reference: ParsedNotes.Reference) async -> CatalogResolution? {
        guard let isrc else { return nil }
        let code = SongID.normalizedISRC(isrc)
        guard !code.isEmpty, let found = try? await source.songs(isrc: code), !found.isEmpty else { return nil }
        let match = found.first { $0.isrc.map(SongID.normalizedISRC) == code } ?? found[0]
        return CatalogResolution(
            reference: reference,
            choice: match,
            confidence: .exact,
            alternatives: [match] + found.filter { $0.appleMusicId != match.appleMusicId }
        )
    }

    /// The songs of an artist the note names, for a new release the search hasn't indexed: the artist after a
    /// dash, else the note's last word and its last two words. Two phrases at most, each needing four
    /// letters or digits; the first that finds songs wins. A busy service skips the phrase.
    private func artistFallback(for reference: ParsedNotes.Reference) async -> [CatalogCandidate] {
        var phrases: [String] = []
        if let hint = reference.artistHint, !hint.isEmpty { phrases.append(hint) }
        let words = reference.query.split(whereSeparator: \.isWhitespace).map(String.init)
        if words.count >= 2 {
            phrases.append(words[words.count - 1])
            phrases.append(words.suffix(2).joined(separator: " "))
        }
        var seen: Set<String> = []
        for phrase in phrases where seen.insert(phrase).inserted {
            if seen.count > 2 { break }
            guard phrase.filter({ $0.isLetter || $0.isNumber }).count >= 4 else { continue }
            if let songs = try? await source.songs(byArtist: phrase), !songs.isEmpty { return songs }
        }
        return []
    }
}
