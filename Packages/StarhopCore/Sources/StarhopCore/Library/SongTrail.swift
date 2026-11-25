/// Song IDs a window keeps across library changes (the map's Back and Forward, a path shown in the sky),
/// brought up to date when songs are re-keyed or deleted.
///
/// `live` answers where a song lives now: its own ID while it's in the library, the ID an alias moved it to
/// (the Apple Music backfill re-keys songs to `am:` IDs), or nil once it's gone.
public enum SongTrail {
    /// A history, each ID followed to where its song lives, the gone ones dropped, and the same song twice in
    /// a row (two songs that became one) kept once.
    public static func following(_ ids: [String], live: (String) -> String?) -> [String] {
        var result: [String] = []
        result.reserveCapacity(ids.count)
        for id in ids {
            guard let now = live(id), now != result.last else { continue }
            result.append(now)
        }
        return result
    }

    /// A path, each stop followed to where its song lives; nil when a stop is gone, since a path with a song
    /// missing isn't a path any more. Stops that became one song are kept once; nil if fewer than two remain.
    public static func followingPath(_ ids: [String], live: (String) -> String?) -> [String]? {
        var result: [String] = []
        result.reserveCapacity(ids.count)
        for id in ids {
            guard let now = live(id) else { return nil }
            if now != result.last { result.append(now) }
        }
        return result.count > 1 ? result : nil
    }
}
