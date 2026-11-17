import StarhopCore

/// StarhopSources: Apple Music (MusicKit), the djay library (Mac), rekordbox XML, CSV, notes text, music
/// files and tags, iTunesLibrary (Mac), GetSongBPM and ShazamKit (1.1). docs/spec/sources.md.
///
/// Readers return plain values and never words; the app writes those. So far:
/// - the djay library on the Mac (`DjayLibraryReader`, over a copy made by `DjayLibrarySnapshot`), with its
///   record format, TSAF (`TSAFDecoder`), and its key index (`DjayKeyMapping`, provisional).
///
/// The rule every reader keeps from the start is below.
public enum StarhopSources {
    /// The BPM and key sources v1's readers write (docs/spec/bpm-key.md, "v1 tier 1 readers"): djay,
    /// rekordbox XML, and file tags from Mixed In Key and Serato, plus bare tags and the Music app's BPM.
    /// A reader never writes `.user`: only the user's own edit is tier 0.
    public static let v1ReaderValueSources: [ValueSource] = [.djay, .rekordbox, .mixedInKey, .serato, .fileTags, .musicApp]
}
