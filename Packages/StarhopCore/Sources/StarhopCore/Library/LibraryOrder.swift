import Foundation

/// How the Library is ordered (docs/design/m0-screens.md, Library, Sorting).
///
/// Titles and artists sort as the rows show them (`DisplayTitle`), ignoring case and accents ("Łaszewo"
/// under L), with numbers in number order. Keys sort round the Camelot wheel, 1A, 1B, 2A, so neighbours sit together, and songs in
/// the same key by tempo. A song missing the value goes last whichever way the order runs. Ties fall back to
/// the title, then the artist, then the ID, so the order never shuffles between launches.
public struct LibraryOrder: Sendable, Hashable {
    public enum Field: String, Sendable, Hashable, CaseIterable {
        case dateAdded
        case title
        case artist
        case bpm
        case key
        case energy
        case links

        /// The way a field first sorts when it's picked: names, tempos and keys up, dates, energy and
        /// links with the most first.
        public var ascendsByDefault: Bool {
            switch self {
            case .title, .artist, .bpm, .key: true
            case .dateAdded, .energy, .links: false
            }
        }
    }

    public var field: Field
    public var ascending: Bool

    public init(field: Field, ascending: Bool) {
        self.field = field
        self.ascending = ascending
    }

    /// `songs` in this order. `links` gives a song's transition count, in and out.
    public func sorted(_ songs: [Song], links: (String) -> Int = { _ in 0 }) -> [Song] {
        let keys = songs.map { SortKey($0, links: links($0.id)) }
        // The positions are sorted rather than the keys: each key holds its song, a big value, and moving
        // 5,000 of them took longer than comparing them. Songs that compare the same keep the order they
        // came in, as a stable sort of the keys kept them.
        return keys.indices
            .sorted { a, b in
                switch compare(keys[a], keys[b]) {
                case .orderedAscending: true
                case .orderedDescending: false
                case .orderedSame: a < b
                }
            }
            .map { keys[$0].song }
    }

    /// Compares two songs as `sorted(_:links:)` would, with their link counts.
    public func compare(_ a: Song, _ b: Song, linksA: Int = 0, linksB: Int = 0) -> ComparisonResult {
        compare(SortKey(a, links: linksA), SortKey(b, links: linksB))
    }

    // MARK: - Comparing

    /// What the order reads from a song, worked out once per sort.
    struct SortKey {
        let song: Song
        let title: String
        let artists: String
        let links: Int

        init(_ song: Song, links: Int) {
            let names = Self.names(title: song.title, artist: song.artist)
            self.song = song
            self.title = names.title
            self.artists = names.artists
            self.links = links
        }

        /// The names as the rows show them (`DisplayTitle`), folded as search folds them, so "Łaszewo" sorts
        /// under L. Remembered by title and artist (`NameMemo`).
        static let names = NameMemo { title, artist in
            let display = DisplayTitle.split(title: title, artist: artist)
            return DisplayTitle.Parts(title: LibraryQuery.fold(display.title), artists: LibraryQuery.fold(display.artists))
        }

        /// 1A is 0, 1B is 1, 2A is 2, up to 12B at 23.
        var wheelPosition: Int? {
            song.effectiveKey.map { key in
                let camelot = Camelot.toCamelot(key)
                return (camelot.number - 1) * 2 + (camelot.letter == .b ? 1 : 0)
            }
        }
    }

    private func compare(_ a: SortKey, _ b: SortKey) -> ComparisonResult {
        let primary: ComparisonResult = switch field {
        case .dateAdded: directed(Self.compare(a.song.addedAt, b.song.addedAt))
        case .title: directed(Self.compareText(a.title, b.title))
        case .artist: directed(Self.compareText(a.artists, b.artists))
        case .bpm: missingLast(a.song.effectiveBPM, b.song.effectiveBPM)
        case .key: keyOrder(a, b)
        case .energy: missingLast(a.song.effectiveEnergy, b.song.effectiveEnergy)
        case .links: directed(Self.compare(a.links, b.links))
        }
        if primary != .orderedSame { return primary }
        return Self.tieBreak(a, b, field: field)
    }

    /// Keys round the wheel, then by tempo the same way, a missing key last.
    private func keyOrder(_ a: SortKey, _ b: SortKey) -> ComparisonResult {
        let byKey = missingLast(a.wheelPosition, b.wheelPosition)
        if byKey != .orderedSame { return byKey }
        return missingLast(a.song.effectiveBPM, b.song.effectiveBPM)
    }

    /// A present value before a missing one in either direction; present values in the order's direction.
    private func missingLast<Value: Comparable>(_ a: Value?, _ b: Value?) -> ComparisonResult {
        switch (a, b) {
        case let (a?, b?): directed(Self.compare(a, b))
        case (.some, .none): .orderedAscending
        case (.none, .some): .orderedDescending
        case (.none, .none): .orderedSame
        }
    }

    private func directed(_ result: ComparisonResult) -> ComparisonResult {
        guard !ascending else { return result }
        switch result {
        case .orderedAscending: return .orderedDescending
        case .orderedDescending: return .orderedAscending
        case .orderedSame: return .orderedSame
        }
    }

    /// Title, artist, then ID, always ascending (the artist first when sorting by artist).
    private static func tieBreak(_ a: SortKey, _ b: SortKey, field: Field) -> ComparisonResult {
        let names = field == .artist
            ? [compareText(a.artists, b.artists), compareText(a.title, b.title)]
            : [compareText(a.title, b.title), compareText(a.artists, b.artists)]
        for result in names where result != .orderedSame {
            return result
        }
        return compare(a.song.id, b.song.id)
    }

    static func compareText(_ a: String, _ b: String) -> ComparisonResult {
        a.compare(b, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive, .numeric])
    }

    private static func compare<Value: Comparable>(_ a: Value, _ b: Value) -> ComparisonResult {
        a < b ? .orderedAscending : a > b ? .orderedDescending : .orderedSame
    }
}
