import Foundation

/// Web bundle (version 1) to native values, per the table in docs/spec/data-model.md (Backups and imports):
///
/// | Web | Native |
/// |---|---|
/// | `tracks` | songs, keeping their IDs |
/// | `links` | transitions, with the deterministic `TransitionID` in place of the `ln:` ID |
/// | `appleId`, `artwork`, `previewUrl` | `appleMusicId`, `artworkURL`, `previewURL` |
/// | `durationMs` | `durationMs`, sourced `appleMusic` when there's an `appleId` (`DurationSource.ofWebLength`) |
/// | `genre` | `genres[0]` |
/// | `highlighted` | `starred` |
/// | `override.bpm` / `.key` / `.energy` | `bpmOverride` / `keyOverride` / `energyOverride` |
/// | `imported` (rekordbox) | tier 1 values, source `rekordbox` |
/// | `analysis` | resolved values sourced `previewEstimate`, analyzer version 1 (`WebTrack.webAnalyzerVersion`) |
/// | epoch milliseconds | `Date` |
///
/// Kept as they are: `url`, the track `rating` and the set `targetMinutes`. Dropped: `analysisError` (a
/// local diagnostic) and the analyzer's extras (chroma, beat offsets, loudness), which nothing native reads.
extension WebBundle {
    /// The bundle as native values. Self-links are dropped (the web's graph ignores them), and links that
    /// land on the same transition ID (a repeated pair, or a mashup saved both ways round) merge into one.
    public func snapshot() -> LibrarySnapshot {
        var songs: [Song] = []
        var songIndex: [String: Int] = [:]
        for track in tracks {
            let song = track.song()
            if let index = songIndex[song.id] {
                songs[index] = songs[index].fillingGaps(from: song)
            } else {
                songIndex[song.id] = songs.count
                songs.append(song)
            }
        }

        var transitions: [Transition] = []
        var transitionIndex: [String: Int] = [:]
        for link in links {
            guard let transition = link.transition else { continue }
            if let index = transitionIndex[transition.id] {
                transitions[index] = transitions[index].fillingGaps(from: transition)
            } else {
                transitionIndex[transition.id] = transitions.count
                transitions.append(transition)
            }
        }

        var seenSets: Set<String> = []
        let setlists = sets.map(\.setlist).filter { seenSets.insert($0.id).inserted }
        var seenIdeas: Set<String> = []
        let ideas = self.ideas.map(\.idea).filter { seenIdeas.insert($0.id).inserted }

        return LibrarySnapshot(songs: songs, transitions: transitions, setlists: setlists, ideas: ideas)
    }
}

extension WebTrack {
    /// The confidence given to a tier 1 value from the user's DJ software: it matches what the decks show.
    static let djSoftwareConfidence = 1.0

    /// The analyzer version a bundle's `analysis` values count as. Only the web's preview analyzer ever wrote
    /// `track.analysis` (web/src/lib/audio/analysis.ts), at its version 1, which is also the version the
    /// native analyzer's floors count from (`ResolvedValue.effectiveAnalyzerVersion`). So they're preview
    /// estimates like the native analyzer's, and a newer analyzer replaces a measure it has moved on (energy
    /// v1, 7 or 8 for nearly every club track) while a better source still replaces all of them. Builds
    /// before 2026-11-18 stored them as `web` (tier 3), which nothing replaced; the store's v6 migration
    /// re-tiers those.
    public static let webAnalyzerVersion = 1

    public func song() -> Song {
        let updated = EpochMilliseconds.date(updatedAt)
        let values = resolvedValues(date: updated)
        return Song(
            id: id,
            title: title,
            artist: artist,
            album: album ?? "",
            durationMs: durationMs,
            durationSource: DurationSource.ofWebLength(durationMs: durationMs, appleMusicId: appleId.nonEmptyText),
            isrc: isrc.nonEmptyText,
            appleMusicId: appleId.nonEmptyText,
            artworkURL: artwork.nonEmptyText,
            previewURL: previewUrl.nonEmptyText,
            url: url.nonEmptyText,
            genres: genre.nonEmptyText.map { [$0] } ?? [],
            releaseDate: WebDateText.date(releaseDate),
            explicit: explicit ?? false,
            bpm: values.bpm,
            key: values.key,
            energy: values.energy,
            bpmOverride: override?.bpm.flatMap(Self.validBPM),
            keyOverride: override?.key,
            energyOverride: override?.energy.flatMap(Self.validEnergy),
            rating: rating,
            notes: notes ?? "",
            tags: tags,
            cues: SongCues(mixIn: cues?.mixIn, mixOut: cues?.mixOut),
            origin: origin?.songOrigin,
            addedAt: EpochMilliseconds.date(addedAt),
            updatedAt: updated
        )
    }

    /// BPM and key from `imported` (rekordbox) win over `analysis`, as in the web's `trackBpm` and
    /// `trackKey`. Energy only ever comes from the analysis. Every value is dated by the track's `updatedAt`,
    /// the last time the web touched it; the analyzer doesn't date its results.
    private func resolvedValues(
        date: Date
    ) -> (bpm: ResolvedValue<Double>?, key: ResolvedValue<MusicalKey>?, energy: ResolvedValue<Int>?) {
        let analysisSource = ValueSource.previewEstimate
        let version = Self.webAnalyzerVersion
        var bpm: ResolvedValue<Double>?
        var key: ResolvedValue<MusicalKey>?
        var energy: ResolvedValue<Int>?

        if let analysis {
            if let value = analysis.bpm.flatMap(Self.validBPM) {
                bpm = ResolvedValue(
                    value: value, source: analysisSource, confidence: analysis.bpmConfidence ?? 0,
                    candidates: (analysis.bpmCandidates ?? []).compactMap { Self.validBPM($0.bpm) }, date: date,
                    analyzerVersion: version
                )
            }
            if let value = analysis.key {
                key = ResolvedValue(
                    value: value, source: analysisSource, confidence: analysis.keyConfidence ?? 0,
                    candidates: (analysis.keyCandidates ?? []).map(\.key), date: date,
                    analyzerVersion: version
                )
            }
            if let value = analysis.energy.flatMap(Self.validEnergy) {
                // The analyzer reports no confidence for energy.
                energy = ResolvedValue(value: value, source: analysisSource, confidence: 0, date: date, analyzerVersion: version)
            }
        }
        if let value = imported?.bpm.flatMap(Self.validBPM) {
            bpm = ResolvedValue(value: value, source: .rekordbox, confidence: Self.djSoftwareConfidence, date: date)
        }
        if let value = imported?.key {
            key = ResolvedValue(value: value, source: .rekordbox, confidence: Self.djSoftwareConfidence, date: date)
        }
        return (bpm, key, energy)
    }

    static func validBPM(_ bpm: Double) -> Double? {
        bpm.isFinite && bpm > 0 ? bpm : nil
    }

    /// Energy is 1 to 10; a value outside is clamped, a non-number dropped.
    static func validEnergy(_ energy: Double) -> Int? {
        guard energy.isFinite else { return nil }
        return Int(min(max(energy.rounded(), 1), 10))
    }
}

extension WebTrackOrigin {
    /// A kind this build doesn't know reads as `backup`: all we know is that it came in from a file.
    var songOrigin: SongOrigin {
        SongOrigin(
            kind: SongOrigin.Kind(rawValue: kind) ?? .backup,
            label: label,
            raw: raw,
            confidence: confidence,
            alternatives: (alternatives ?? []).map(\.catalogCandidate)
        )
    }
}

extension WebCandidate {
    var catalogCandidate: CatalogCandidate {
        CatalogCandidate(
            appleMusicId: appleId,
            title: title,
            artist: artist,
            album: album,
            artworkURL: artwork.nonEmptyText,
            durationMs: durationMs,
            previewURL: previewUrl.nonEmptyText,
            url: url.nonEmptyText,
            isrc: isrc.nonEmptyText,
            genres: genre.nonEmptyText.map { [$0] } ?? [],
            releaseDate: WebDateText.date(releaseDate),
            explicit: explicit ?? false
        )
    }
}

extension WebLink {
    /// The prefix of the link IDs `web/tools/make-seed.mjs` gives the links it reads from Nick's notes.
    static let notesLinkPrefix = "ln:notes"

    /// The native transition, or nil for a self-link. The web doesn't record where a link came from: the
    /// seed's notes links (`ln:notes0` and on) read as `notes`, everything else as `manual`.
    public var transition: Transition? {
        guard from != to else { return nil }
        let source: TransitionSource = (id?.hasPrefix(Self.notesLinkPrefix) ?? false) ? .notes : .manual
        return Transition(
            from: from,
            to: to,
            kind: kind,
            rating: rating,
            technique: technique,
            bars: bars,
            outAt: outAt,
            inAt: inAt,
            notes: notes ?? "",
            toKey: Transition.playedKey(inNotes: notes ?? ""),
            status: status,
            source: source,
            starred: highlighted ?? false,
            createdAt: EpochMilliseconds.date(createdAt),
            updatedAt: EpochMilliseconds.date(updatedAt)
        )
    }
}

extension WebSet {
    /// A web set is a full set. Its free-text `date` is kept when it reads as an ISO 8601 date.
    public var setlist: Setlist {
        Setlist(
            id: id,
            kind: .set,
            name: name,
            notes: notes ?? "",
            date: WebDateText.date(date),
            items: items.map { SetItem(itemID: $0.id, songID: $0.trackId, note: $0.note ?? "") },
            targetMinutes: targetMinutes,
            createdAt: EpochMilliseconds.date(createdAt),
            updatedAt: EpochMilliseconds.date(updatedAt)
        )
    }
}

extension WebIdea {
    public var idea: Idea {
        Idea(id: id, text: text, kind: kind, source: source, createdAt: EpochMilliseconds.date(createdAt))
    }
}

extension Optional where Wrapped == String {
    /// The text, or nil when it's nil or empty.
    var nonEmptyText: String? {
        switch self {
        case let .some(text) where !text.isEmpty: text
        default: nil
        }
    }
}
