import Foundation

/// What Booth's Live Activity shows of a night (docs/design/booth-live-activity.md): Now and Up Next, and
/// nothing else. Values only, as `BoothPlan` is: the app turns them into words and key codes for the
/// activity's content state, and pushes an update only when this changes.
///
/// There's a glance only once the night has a Now (Booth opened empty starts nothing). The position runs by
/// itself from `Now.positionStart`, so the glance doesn't change while a song plays.
public struct BoothGlance: Sendable, Hashable {
    public struct Now: Sendable, Hashable {
        public let songID: String
        public let title: String
        /// The key it's playing in: the one the transition it came in by shifts it to, else its own.
        public let key: MusicalKey?
        /// `key` is the shifted one (`⑂ 2B`).
        public let isKeyShifted: Bool
        public let bpm: Double?
        /// When the position estimate read zero: Mixed In's time minus Now's in cue, so the estimate at any
        /// moment is the time since. Nil for the night's first song, which nothing mixed in.
        public let positionStart: Date?
        /// The song's length in seconds, when it's known.
        public let length: Double?
    }

    public struct Next: Sendable, Hashable {
        public let songID: String
        public let title: String
        /// The key it's played in for this hop: the transition's, else its own.
        public let key: MusicalKey?
        public let isKeyShifted: Bool
        public let bpm: Double?
        /// The saved transition's cues and technique; nil for an untried pick.
        public let cueOut: Double?
        public let cueIn: Double?
        public let technique: Technique?
        /// No saved transition from Now into it (a Could Work pick, a request with no route, a route's
        /// untried hop): the hop line is dashed and Mix check's band says how.
        public let isUntried: Bool
    }

    /// The night's ID: one activity per night.
    public let nightID: String
    public let now: Now
    /// Nil when nothing's picked ("Pick what's next").
    public let next: Next?
    /// The title of the song Back returns to; nil on the night's first song, which has no Back. Empty when
    /// that song has left the library (Back still works; VoiceOver says plain "Back").
    public let backTo: String?

    /// The glance for `night`, or nil while it has no Now (or Now isn't in the library).
    /// - Parameters:
    ///   - plan: The plan for the night as it stands (`BoothPlan`), for Up Next's saved transition.
    ///   - song: Looks a song up in the library by ID.
    ///   - graph: The saved transitions, for the key Now plays in and its in cue.
    public init?(night: BoothNight, plan: BoothPlan, song: (String) -> Song?, graph: TransitionGraph) {
        guard let played = night.now, let nowSong = song(played.songID), !nowSong.isDeleted else { return nil }
        nightID = night.id
        let shifted = night.nowPlayedKey(in: graph)
        // Zero at Mixed In minus the in cue: `BoothNight.position(at:in:)` is the time since.
        let start = night.position(at: played.mixedInAt, in: graph).map { played.mixedInAt.addingTimeInterval(-$0) }
        let parts = DisplayTitle.split(nowSong)
        now = Now(
            songID: nowSong.id, title: parts.title, key: shifted ?? nowSong.effectiveKey, isKeyShifted: shifted != nil,
            bpm: nowSong.effectiveBPM, positionStart: start,
            length: nowSong.durationMs.flatMap { $0 > 0 ? Double($0) / 1000 : nil }
        )
        backTo = night.previousID.map { id in song(id).map { DisplayTitle.split($0).title } ?? "" }
        guard let upNext = night.upNext, let nextSong = song(upNext.songID), !nextSong.isDeleted else {
            next = nil
            return
        }
        let link = plan.upNextLink?.songID == nextSong.id ? plan.upNextLink : nil
        next = Next(
            songID: nextSong.id, title: DisplayTitle.split(nextSong).title,
            key: link?.nextKey ?? nextSong.effectiveKey, isKeyShifted: link?.nextKey != nil,
            bpm: nextSong.effectiveBPM, cueOut: link?.cueOut, cueIn: link?.cueIn, technique: link?.technique,
            isUntried: link == nil
        )
    }
}
