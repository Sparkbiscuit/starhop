import Synchronization

/// Work done on names, remembered for every caller on every thread, as `DisplayTitle.cached` remembers its
/// split. Folding and normalizing names is the slow part of the Library's sort and search, Jot's matching,
/// Go to Song and adding a song: over 5,000 songs each pass did it for every name again, 30 to 120 ms each
/// time, on every keystroke. With the names remembered, a pass only looks them up, and a library change
/// works out only the names that changed. The value is whatever `make` returns for the key, so a result
/// never depends on whether it was remembered.
final class NameMemo<Key: Hashable & Sendable, Value: Sendable>: Sendable {
    private let values = Mutex<[Key: Value]>([:])
    private let make: @Sendable (Key) -> Value

    init(_ make: @escaping @Sendable (Key) -> Value) {
        self.make = make
    }

    /// How many values are remembered now.
    var count: Int { values.withLock(\.count) }

    func callAsFunction(_ key: Key) -> Value {
        if let known = values.withLock({ $0[key] }) { return known }
        // Made outside the lock: two threads may make the same value once each, and agree.
        let made = make(key)
        values.withLock { values in
            // Far more than a library's songs (`DisplayTitle.cacheLimit`), so a big library's names all stay.
            if values.count >= DisplayTitle.cacheLimit { values.removeAll(keepingCapacity: true) }
            values[key] = made
        }
        return made
    }
}

/// A song's title and artist, as stored: what most of the remembered work is keyed by.
struct NamePair: Hashable, Sendable {
    let title: String
    let artist: String
}

extension NameMemo where Key == NamePair {
    convenience init(_ make: @escaping @Sendable (_ title: String, _ artist: String) -> Value) {
        self.init { pair in make(pair.title, pair.artist) }
    }

    func callAsFunction(title: String, artist: String) -> Value {
        self(NamePair(title: title, artist: artist))
    }
}
