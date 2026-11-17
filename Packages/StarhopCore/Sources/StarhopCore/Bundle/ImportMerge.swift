import Foundation

// Re-importing never overwrites edits (web/src/lib/state.ts: mergeBundle, addLink, addCandidates).
//
// When a file brings a record the library already has, the library's record is kept and only its gaps are
// filled: an empty text, a missing link or number, an unrated rating. A status only ever moves forward, and
// a BPM, key or energy value is replaced only by one from a better tier of the source ladder
// (docs/spec/bpm-key.md), which never beats the user's own tier 0. None of these touch `updatedAt`; the
// importer stamps it when something actually changed.

extension ResolvedValue {
    /// The existing value, unless the incoming one comes from a strictly better tier.
    static func keeping(_ existing: Self?, unlessBetter incoming: Self?) -> Self? {
        guard let existing else { return incoming }
        guard let incoming, incoming.source.tier < existing.source.tier else { return existing }
        return incoming
    }
}

extension Song {
    /// This song with its gaps filled from `incoming`; anything already set stays.
    public func fillingGaps(from incoming: Song) -> Song {
        var song = self
        if song.title.isEmpty { song.title = incoming.title }
        if song.artist.isEmpty { song.artist = incoming.artist }
        if song.album.isEmpty { song.album = incoming.album }
        if song.durationMs == nil {
            song.durationMs = incoming.durationMs
            song.durationSource = incoming.durationSource
        } else if song.durationMs == incoming.durationMs {
            // The same length, and the file knows where it came from.
            song.durationSource = song.durationSource ?? incoming.durationSource
        }
        song.isrc = song.isrc ?? incoming.isrc
        song.appleMusicId = song.appleMusicId ?? incoming.appleMusicId
        song.artworkURL = song.artworkURL ?? incoming.artworkURL
        song.previewURL = song.previewURL ?? incoming.previewURL
        song.url = song.url ?? incoming.url
        if song.genres.isEmpty { song.genres = incoming.genres }
        song.releaseDate = song.releaseDate ?? incoming.releaseDate
        song.refs = song.refs.fillingGaps(from: incoming.refs)

        song.bpm = .keeping(song.bpm, unlessBetter: incoming.bpm)
        song.key = .keeping(song.key, unlessBetter: incoming.key)
        song.energy = .keeping(song.energy, unlessBetter: incoming.energy)
        song.bpmOverride = song.bpmOverride ?? incoming.bpmOverride
        song.keyOverride = song.keyOverride ?? incoming.keyOverride
        song.energyOverride = song.energyOverride ?? incoming.energyOverride

        song.rating = Rating.filling(song.rating, from: incoming.rating)
        if song.notes.isEmpty { song.notes = incoming.notes }
        if song.tags.isEmpty { song.tags = incoming.tags }
        song.cues = SongCues(mixIn: song.cues.mixIn ?? incoming.cues.mixIn, mixOut: song.cues.mixOut ?? incoming.cues.mixOut)
        song.origin = song.origin ?? incoming.origin
        return song
    }
}

extension Song {
    /// This song with only the DJ's own details filled from `old`, a song under an ID that has since moved
    /// here (a re-key's alias): notes, tags, the rating, cue points and the BPM, key and energy overrides.
    /// That's what `SongRekey` carries across. The catalog fields and the resolved BPM, key and energy
    /// describe the old identity's recording, which may be another song altogether, so they never cross.
    public func fillingDJDetails(from old: Song) -> Song {
        var song = self
        if song.notes.isEmpty { song.notes = old.notes }
        if song.tags.isEmpty { song.tags = old.tags }
        song.rating = Rating.filling(song.rating, from: old.rating)
        song.cues = SongCues(mixIn: song.cues.mixIn ?? old.cues.mixIn, mixOut: song.cues.mixOut ?? old.cues.mixOut)
        song.bpmOverride = song.bpmOverride ?? old.bpmOverride
        song.keyOverride = song.keyOverride ?? old.keyOverride
        song.energyOverride = song.energyOverride ?? old.energyOverride
        return song
    }
}

extension SongRefs {
    func fillingGaps(from incoming: SongRefs) -> SongRefs {
        SongRefs(
            spotifyURI: spotifyURI ?? incoming.spotifyURI,
            soundcloudURL: soundcloudURL ?? incoming.soundcloudURL,
            rekordboxTrackID: rekordboxTrackID ?? incoming.rekordboxTrackID,
            djayTitleID: djayTitleID ?? incoming.djayTitleID,
            fileFingerprint: fileFingerprint ?? incoming.fileFingerprint
        )
    }
}

extension Rating {
    /// The web's `existing.rating || incoming.rating`: unrated and missing both count as a gap.
    static func filling(_ existing: Rating?, from incoming: Rating?) -> Rating? {
        guard let incoming else { return existing }
        guard let existing else { return incoming }
        return existing == .unrated ? incoming : existing
    }
}

extension Transition {
    /// The web's `addLink` on a pair that's already saved: fill the rating when unrated, the notes when
    /// empty, the technique, bars and cue points when missing, and move the status forward, never back.
    public func fillingGaps(from incoming: Transition) -> Transition {
        let other = incoming.oriented(like: self)
        var transition = self
        if transition.rating == .unrated { transition.rating = other.rating }
        if transition.notes.isEmpty { transition.notes = other.notes }
        transition.technique = transition.technique ?? other.technique
        transition.bars = transition.bars ?? other.bars
        transition.outAt = transition.outAt ?? other.outAt
        transition.inAt = transition.inAt ?? other.inAt
        transition.fromKey = transition.fromKey ?? other.fromKey
        transition.toKey = transition.toKey ?? other.toKey
        transition.status = transition.status.advanced(to: other.status)
        return transition
    }

    /// Two saved transitions that become one, as when a re-key lands two pairs on the same ID. Both were
    /// the user's, so this follows the sync merge (docs/spec/data-model.md): the higher rating, the further
    /// status, either star, and the earlier creation; text and numbers fill each other's gaps.
    public func merged(with other: Transition) -> Transition {
        let other = other.oriented(like: self)
        var transition = self
        transition.rating = max(transition.rating, other.rating)
        transition.status = transition.status.advanced(to: other.status)
        if transition.notes.isEmpty { transition.notes = other.notes }
        transition.technique = transition.technique ?? other.technique
        transition.bars = transition.bars ?? other.bars
        transition.outAt = transition.outAt ?? other.outAt
        transition.inAt = transition.inAt ?? other.inAt
        transition.fromKey = transition.fromKey ?? other.fromKey
        transition.toKey = transition.toKey ?? other.toKey
        transition.starred = transition.starred || other.starred
        transition.createdAt = min(transition.createdAt, other.createdAt)
        return transition
    }

    /// A mashup saved the other way round, turned to match `reference`, so its cue points line up.
    func oriented(like reference: Transition) -> Transition {
        guard kind == .mashup, from == reference.to, to == reference.from else { return self }
        return Transition(
            from: to, to: from, kind: kind, rating: rating, technique: technique, bars: bars,
            outAt: inAt, inAt: outAt, notes: notes, fromKey: toKey, toKey: fromKey, status: status, source: source,
            starred: starred,
            createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt
        )
    }

    /// The same transition with its ID derived from `from`, `to` and `kind`, as every saved one must be.
    /// A decoded record keeps whatever ID it carried, so imports pass through here.
    public func withDerivedID() -> Transition {
        guard id != TransitionID.make(from: from, to: to, kind: kind) else { return self }
        return Transition(
            from: from, to: to, kind: kind, rating: rating, technique: technique, bars: bars,
            outAt: outAt, inAt: inAt, notes: notes, fromKey: fromKey, toKey: toKey, status: status, source: source,
            starred: starred,
            createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt
        )
    }

    /// The same transition between other songs: a new ID, everything else kept. For re-keys and aliases.
    public func moved(from newFrom: String, to newTo: String) -> Transition {
        Transition(
            from: newFrom, to: newTo, kind: kind, rating: rating, technique: technique, bars: bars,
            outAt: outAt, inAt: inAt, notes: notes, fromKey: fromKey, toKey: toKey, status: status, source: source,
            starred: starred,
            createdAt: createdAt, updatedAt: updatedAt, deletedAt: deletedAt
        )
    }
}

extension Setlist {
    /// A set already in the library keeps its name, songs and order; only empty details are filled.
    public func fillingGaps(from incoming: Setlist) -> Setlist {
        var setlist = self
        if setlist.name.isEmpty { setlist.name = incoming.name }
        if setlist.notes.isEmpty { setlist.notes = incoming.notes }
        if setlist.venue.isEmpty { setlist.venue = incoming.venue }
        setlist.date = setlist.date ?? incoming.date
        setlist.energyShape = setlist.energyShape ?? incoming.energyShape
        setlist.targetMinutes = setlist.targetMinutes ?? incoming.targetMinutes
        return setlist
    }
}

extension Idea {
    /// An idea already in the library stays as it is, apart from a missing source.
    public func fillingGaps(from incoming: Idea) -> Idea {
        var idea = self
        idea.source = idea.source ?? incoming.source
        return idea
    }
}
