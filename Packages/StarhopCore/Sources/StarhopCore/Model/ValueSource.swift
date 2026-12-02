import Foundation

/// Where a BPM, key or energy value came from.
///
/// The ladder in docs/spec/bpm-key.md ("Sources, best first"), plus `web` for a value whose origin this build
/// doesn't know. Raw values are stored and synced: add cases, never rename one.
public enum ValueSource: String, Codable, Sendable, Hashable, CaseIterable {
    // Tier 0: the user.

    /// Typed, tapped (tap tempo) or picked from the candidates. Locks the value.
    case user

    // Tier 1: the user's own DJ software, which matches what the decks show.

    case djay
    /// rekordbox XML (`AverageBpm`, `Tonality`).
    case rekordbox
    /// Mixed In Key tags (TKEY and TBPM, or "8A - 126" in the comment).
    case mixedInKey
    /// Traktor NML (`TEMPO BPM`, `MUSICAL_KEY`). Later.
    case traktor
    /// Serato (BPM in the "Serato Autotags" frame, key in TKEY).
    case serato
    /// Engine DJ (`m.db`). Later.
    case engineDJ

    // Tier 2.

    /// The shared knowledge base, only when two or more independent DJs agree (1.1).
    case community
    /// Starhop's own analysis of a whole local file.
    case fullTrackAnalysis

    // Tier 3.

    /// Bare file tags of unknown origin: ID3 TBPM and TKEY, MP4 `tmpo`, Vorbis BPM and INITIALKEY.
    case fileTags
    /// The BPM typed into Apple's Music app (`beatsPerMinute`).
    case musicApp
    /// A playlist exported from Spotify (Exportify's Tempo, Key and Mode columns): "Spotify (exported)" in
    /// docs/spec/sources.md, CSV.
    case playlistExport
    /// A value whose origin this build doesn't know: a source a newer build added (`reading(_:)`). Builds
    /// before 2026-11-18 also stored a web bundle's `analysis` values as `web`; those are the web analyzer's
    /// preview estimates, now imported as such, and the store's v6 migration re-tiers the stored ones.
    case web
    /// The sender's value, from a share link (docs/design/share-links.md): another DJ's library, its origin
    /// unknown, so it sits with the tags in tier 3, as `web` does.
    case shared

    // Tier 4: weak votes.

    /// GetSongBPM, free with a backlink.
    case getSongBPM
    /// Estimated from the 30-second Apple preview. Last resort, labelled "estimated", behind a switch.
    case previewEstimate

    /// 0 is best. A value from a better tier replaces one from a worse tier; the user's own tier 0 always
    /// wins. `web` sits with the tags in tier 3: its origin is unknown, so a full-track analysis should
    /// replace it and a preview estimate shouldn't.
    public var tier: Int {
        switch self {
        case .user: 0
        case .djay, .rekordbox, .mixedInKey, .traktor, .serato, .engineDJ: 1
        case .community, .fullTrackAnalysis: 2
        case .fileTags, .musicApp, .playlistExport, .web, .shared: 3
        case .getSongBPM, .previewEstimate: 4
        }
    }

    /// True for the user's own DJ software (tier 1): the display prefers it, since it matches the decks.
    public var isDJSoftware: Bool {
        tier == 1
    }

    /// A source read from storage, a backup or iCloud. One a newer build added reads as `web`: its origin
    /// is unknown to this build, which is what `web` means, and tier 3 keeps it from being replaced by a
    /// preview estimate. The value itself is kept, never dropped (iCloud keeps the raw source too:
    /// docs/plans/sync.md).
    public static func reading(_ rawValue: String) -> ValueSource {
        ValueSource(rawValue: rawValue) ?? .web
    }
}

/// A BPM, key or energy value with its provenance: the value, where it came from, how sure that source
/// is, up to three candidates, and when it was resolved (docs/spec/bpm-key.md).
///
/// It's replaced whole when a better source arrives, so its fields are constants. The confidence is a
/// ranking signal from 0 to 1, not a calibrated probability, and the UI never shows it as a percentage.
public struct ResolvedValue<Value: Codable & Sendable & Hashable>: Codable, Sendable, Hashable {
    /// The most candidates a value keeps.
    public static var maxCandidates: Int { 3 }

    public let value: Value
    public let source: ValueSource
    /// 0 to 1. Clamped; NaN reads as 0.
    public let confidence: Double
    /// The top hypotheses, best first (they may include `value`). At most three.
    public let candidates: [Value]
    /// When the source produced the value.
    public let date: Date
    /// For Starhop's own analyzer (`previewEstimate`, `fullTrackAnalysis`): the analyzer version that
    /// made it, so a newer analyzer knows to estimate again. Nil for every other source, and for estimates
    /// from before versions were recorded, which were the web's analyzer, version 1.
    public let analyzerVersion: Int?

    public init(
        value: Value, source: ValueSource, confidence: Double, candidates: [Value] = [], date: Date,
        analyzerVersion: Int? = nil
    ) {
        self.value = value
        self.source = source
        self.confidence = Self.clamped(confidence)
        self.candidates = Array(candidates.prefix(Self.maxCandidates))
        self.date = date
        self.analyzerVersion = analyzerVersion
    }

    /// Decoded values keep the same promises as constructed ones. A source this build doesn't know reads
    /// as `ValueSource.reading(_:)` says, rather than failing the whole song.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            value: try container.decode(Value.self, forKey: .value),
            source: ValueSource.reading(try container.decode(String.self, forKey: .source)),
            confidence: try container.decode(.confidence, default: 0),
            candidates: try container.decode(.candidates, default: []),
            date: try container.decode(Date.self, forKey: .date),
            analyzerVersion: try container.decodeIfPresent(Int.self, forKey: .analyzerVersion)
        )
    }

    private static func clamped(_ confidence: Double) -> Double {
        confidence.isNaN ? 0 : min(max(confidence, 0), 1)
    }
}
