import StarhopCore

/// StarhopSources: Apple Music (MusicKit), the djay library (Mac), rekordbox XML, CSV, notes text, music
/// files and tags, iTunesLibrary (Mac), GetSongBPM and ShazamKit (1.1). docs/spec/sources.md.
///
/// An empty stub until M1. It states the one rule its readers must keep from the start.
public enum StarhopSources {
    /// The BPM and key sources v1's readers write (docs/spec/bpm-key.md, "v1 tier 1 readers"): djay,
    /// rekordbox XML, and file tags from Mixed In Key and Serato, plus bare tags and the Music app's BPM.
    /// A reader never writes `.user`: only the user's own edit is tier 0.
    public static let v1ReaderValueSources: [ValueSource] = [.djay, .rekordbox, .mixedInKey, .serato, .fileTags, .musicApp]
}
