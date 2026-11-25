import Foundation

extension TryNextPicks {
    /// Why `picks` came back with nothing, for the Try Next widget to say so truthfully.
    public enum Shortfall: Sendable, Hashable {
        /// Fewer than two songs have both a key and a BPM yet (the previews are still being read), so there is
        /// nothing to compare, and "every pair is already a transition" would be false.
        case stillReading
        /// Two or more songs are readable and none of their fitting pairs is untried: they're all transitions.
        case allTried
    }

    /// How many songs the mix check can use: live, with a key and a BPM (the song's own, or an estimate).
    public static func comparableCount(in songs: [Song]) -> Int {
        songs.reduce(0) { count, song in
            !song.isDeleted && song.effectiveKey != nil && song.effectiveBPM != nil ? count + 1 : count
        }
    }

    /// Why a library whose picks are empty has none. "All tried" is only true when at least two songs have
    /// both a key and a BPM; before that the library is still being read (2026-11-24: with no songs analysed
    /// yet, the widget said every pair was already a transition).
    public static func shortfall(songs: [Song]) -> Shortfall {
        comparableCount(in: songs) >= 2 ? .allTried : .stillReading
    }
}
