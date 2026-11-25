import Foundation

/// The songs added most recently, newest first: Jot's Recent, before anything is typed.
public enum RecentSongs {
    /// The newest `count` of `songs`, newest first; songs added at the same moment keep the order they're
    /// given in. The same as `songs.sorted { $0.addedAt > $1.addedAt }.prefix(count)`, with the positions
    /// sorted rather than the songs, since moving 5,000 songs, each a big value, took most of the time.
    public static func newest(_ songs: [Song], count: Int) -> [Song] {
        songs.indices
            .sorted { a, b in
                songs[a].addedAt != songs[b].addedAt ? songs[a].addedAt > songs[b].addedAt : a < b
            }
            .prefix(count)
            .map { songs[$0] }
    }
}
