import Foundation
#if os(iOS)
import ActivityKit
#endif

/// What Booth's Live Activity draws (docs/design/booth-live-activity.md): Now and Up Next, as words and
/// key codes the app has already worked out, since the widget extension has no library and no StarhopCore.
/// Key colours come from the codes (`KeyPalette`, compiled into the extension). The app and the extension
/// both compile this file; the app builds it from the night (`BoothLiveActivity`) and sends it only when it
/// changes. The position runs by itself from `Now.positionStart`, so nothing is sent while a song plays.
struct BoothActivityState: Codable, Hashable, Sendable {
    struct Now: Codable, Hashable, Sendable {
        var title: String
        /// The Camelot code it's playing in ("2B"), the shifted one if `isKeyShifted`; nil with no key.
        var key: String?
        var isKeyShifted: Bool
        /// A whole number ("126"), or nil with no tempo.
        var bpm: String?
        /// When the position estimate read 0:00 (Mixed In's time minus Now's in cue); nil for the night's
        /// first song, which shows no estimate.
        var positionStart: Date?
        /// The song's length in seconds, when it's known.
        var length: Double?
        /// What VoiceOver reads for Now ("Now, brand new chanel$, 2B, 126 BPM").
        var spoken: String
    }

    struct Next: Codable, Hashable, Sendable {
        var title: String
        /// The Camelot code it's played in for the hop ("2B"); nil with no key.
        var key: String?
        var isKeyShifted: Bool
        var bpm: String?
        /// No saved transition from Now: the hop line is dashed.
        var isUntried: Bool
        /// The one line of how, or nil when there's nothing to say.
        var how: How?
        /// What VoiceOver reads for Up Next ("Up next, Wasted, played in 2B, out at 3 minutes 12 seconds").
        var spoken: String
    }

    enum How: Codable, Hashable, Sendable {
        /// A saved transition's cues ("Out 3:12 → In 0:32", drawn mono) and technique ("Echo Out", drawn in
        /// the proportional face after a dot), each nil when it's missing; never both.
        case proven(cues: String?, technique: String?)
        /// The 14:30 build's line, cues and technique in one, all mono. Kept so an activity that build
        /// started still reads after an update; the app no longer sends it.
        case cues(String)
        /// Mix check's band for an untried pick: its word in its colour, then the reason, trick first.
        case band(Band, word: String, reason: String)
    }

    /// Mix check's bands, drawn in `bandGood`, `bandTrick` and `bandHard`.
    enum Band: String, Codable, Hashable, Sendable {
        case good
        case trick
        case hard
    }

    var now: Now
    /// Nil when nothing's picked: "Pick what's next". The island's Mixed In shows only with one.
    var next: Next?
    /// The title of the song the island's Back returns to; nil on the night's first song, which has no
    /// Back. Empty when that song has left the library.
    var backTo: String?
}

#if os(iOS)
/// Booth's Live Activity, one per night (iPhone; the iPad shows none, and the Mac has Booth's window).
struct BoothActivityAttributes: ActivityAttributes {
    typealias ContentState = BoothActivityState

    /// The night's ID (`BoothNight.id`), so a relaunch finds the activity for the open night.
    let nightID: String
}
#endif
