import Foundation

/// A set or chain laid out for export: its songs in running order, each with where it starts and the saved
/// transition into the next song (the web's `setRows`, `web/src/lib/export.ts`). Every export format is a
/// function of this value, so they all agree on the order and on which transition sits between which songs.
///
/// - **Songs.** One row per slot whose song is in the library, in order, numbered from 1. A slot whose song
///   has gone (deleted, or never imported) leaves no row, as the set page leaves it out, and the transition
///   between the songs either side of it is looked up for the two that remain.
/// - **Transition.** The saved transition from a row's song into the next row's song: a plain transition if
///   there is one, else a mashup between the pair (which joins them from either side). Deleted transitions
///   don't count. The last row has none.
/// - **Start.** Seconds from the start of the set, the sum of the songs before it. A song with no length
///   counts as zero, as in the web.
public struct ExportedSet: Sendable, Hashable {
    /// One song in the set.
    public struct Row: Sendable, Hashable, Identifiable {
        /// From 1.
        public let position: Int
        public let song: Song
        /// Seconds into the set when this song starts.
        public let startSeconds: Double
        /// The saved way into the next song, if there is one.
        public let transition: Transition?

        public var id: Int { position }
    }

    /// The set's name, or `untitledName` when it has none.
    public let name: String
    /// What the file name falls back to when the name has nothing a file name can hold.
    public let untitledName: String
    public let kind: Setlist.Kind
    public let date: Date?
    public let rows: [Row]

    /// - Parameters:
    ///   - songs: The library's songs. Tombstoned ones are ignored.
    ///   - transitions: The library's transitions. Tombstoned ones are ignored.
    ///   - untitledName: The words for a set with no name ("Untitled"): a package never writes user-facing
    ///     text, so the app passes its own.
    public init(setlist: Setlist, songs: [Song], transitions: [Transition], untitledName: String) {
        name = Self.displayName(for: setlist, untitledName: untitledName)
        self.untitledName = untitledName
        kind = setlist.kind
        date = setlist.date

        let songsByID = Dictionary(songs.filter { !$0.isDeleted }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let shown = setlist.items.compactMap { songsByID[$0.songID] }

        // Sorted by ID first, so a pair with two records (which the IDs rule out) still reads the same way
        // every time.
        let live = transitions.filter { !$0.isDeleted }.sorted { $0.id < $1.id }
        let plain = Dictionary(
            live.filter { $0.kind == .transition }.map { (Pair($0.from, $0.to), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let mashups = Dictionary(
            live.filter { $0.kind == .mashup }.map { (Pair($0.from, $0.to).sorted, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var start = 0.0
        var rows: [Row] = []
        for (index, song) in shown.enumerated() {
            let next = index + 1 < shown.count ? shown[index + 1] : nil
            let pair = next.map { Pair(song.id, $0.id) }
            rows.append(Row(
                position: index + 1,
                song: song,
                startSeconds: start,
                transition: pair.flatMap { plain[$0] ?? mashups[$0.sorted] }
            ))
            start += Double(max(0, song.durationMs ?? 0)) / 1000
        }
        self.rows = rows
    }

    /// The songs in order.
    public var songs: [Song] {
        rows.map(\.song)
    }

    /// Also used by the image export, whose rows don't need the transition or duration calculations.
    public static func displayName(for setlist: Setlist, untitledName: String) -> String {
        setlist.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? untitledName : setlist.name
    }

    private struct Pair: Hashable {
        let a: String
        let b: String

        init(_ a: String, _ b: String) {
            self.a = a
            self.b = b
        }

        /// The same pair with the smaller ID first, for a mashup, which has no direction.
        var sorted: Pair {
            a <= b ? self : Pair(b, a)
        }
    }
}
