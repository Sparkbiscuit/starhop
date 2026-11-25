import Synchronization

extension DisplayTitle {
    /// `split`, remembered by title and artist for every caller on every thread. The screens ask for a song's
    /// parts many times over (the Star Map asked for 2,000 on every library change), and the library fills it
    /// off the main actor as it reads the songs (`LibraryModel`), so the main actor only looks them up.
    public static func cached(title: String, artist: String) -> Parts {
        cache.parts(title: title, artist: artist)
    }

    public static func cached(_ song: Song) -> Parts {
        cache.parts(title: song.title, artist: song.artist)
    }

    /// How many title and artist pairs the cache holds before it starts again: far more than a library's
    /// songs, so a big library's names all stay while titles are edited.
    static let cacheLimit = 20_000

    private static let cache = Cache()

    private final class Cache: Sendable {
        private struct Key: Hashable, Sendable {
            let title: String
            let artist: String
        }

        private let parts = Mutex<[Key: Parts]>([:])

        func parts(title: String, artist: String) -> Parts {
            let key = Key(title: title, artist: artist)
            if let known = parts.withLock({ $0[key] }) { return known }
            // Split outside the lock: two threads may split the same pair once each, and agree.
            let split = DisplayTitle.split(title: title, artist: artist)
            parts.withLock { parts in
                if parts.count >= DisplayTitle.cacheLimit { parts.removeAll(keepingCapacity: true) }
                parts[key] = split
            }
            return split
        }
    }
}
