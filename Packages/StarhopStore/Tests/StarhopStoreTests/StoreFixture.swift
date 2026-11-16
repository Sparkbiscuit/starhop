import Foundation
import StarhopCore

/// A small made-up web library, and helpers shared by the store's suites.
enum StoreFixture {
    /// 2026-11-15T20:22:00Z in epoch milliseconds.
    static let base: Double = 1_794_774_120_000

    static func ms(_ seconds: Double) -> Double {
        base + seconds * 1000
    }

    static func date(_ seconds: Double) -> Date {
        EpochMilliseconds.date(ms(seconds))
    }

    /// When the tests import: a day after the fixture's records.
    static let importDate = date(86_400)

    static let analysis = WebAnalysis(
        version: 1, bpm: 124.2, bpmConfidence: 0.81,
        bpmCandidates: [WebTempoCandidate(bpm: 124.2, score: 0.9), WebTempoCandidate(bpm: 62.1, score: 0.4)],
        key: MusicalKey(tonic: 9, mode: .minor), keyConfidence: 0.42,
        keyCandidates: [WebKeyCandidate(key: MusicalKey(tonic: 9, mode: .minor), score: 0.42)],
        energy: 7
    )

    static let first = TransitionID.make(from: "am:101", to: "am:202", kind: .transition)
    static let second = TransitionID.make(from: "am:202", to: "local:abc", kind: .transition)
    static let mashup = TransitionID.make(from: "am:101", to: "local:abc", kind: .mashup)

    static func bundle() -> WebBundle {
        WebBundle(
            exportedAt: "2026-11-15T20:30:00.000Z",
            tracks: [
                WebTrack(
                    id: "am:101", appleId: "101", title: "Night Drive", artist: "Glass Harbor", album: "Coastline",
                    artwork: "https://example.com/101/{w}x{h}bb.jpg", durationMs: 201_000,
                    previewUrl: "https://example.com/101.m4a", url: "https://music.apple.com/us/song/101",
                    isrc: "USX9P2400101", genre: "Dance", releaseDate: "2024-06-01T12:00:00Z", explicit: true,
                    analysis: analysis, rating: 4, tags: ["opener"], notes: "Big intro",
                    cues: WebCues(mixIn: 16, mixOut: 180.5),
                    origin: WebTrackOrigin(kind: "notes", raw: "night drive", confidence: .check, alternatives: [
                        WebCandidate(appleId: "102", title: "Night Drive", artist: "Other Band", releaseDate: "2020-01-01"),
                    ]),
                    addedAt: ms(0), updatedAt: ms(5)
                ),
                WebTrack(
                    id: "am:202", appleId: "202", title: "Low Tide", artist: "Glass Harbor",
                    override: WebValues(bpm: 126, key: MusicalKey(tonic: 2, mode: .major), energy: 8),
                    imported: WebValues(bpm: 125.5, key: MusicalKey(tonic: 7, mode: .minor)),
                    addedAt: ms(1)
                ),
                WebTrack(id: "local:abc", title: "Warehouse Edit", artist: "", notes: "Find the vinyl rip", addedAt: ms(2)),
            ],
            links: [
                WebLink(id: "ln:notes0", from: "am:101", to: "am:202", rating: 3, notes: "In G♭", status: .tested, createdAt: ms(10)),
                WebLink(id: "ln:k3j2", from: "am:202", to: "local:abc", technique: .echo, bars: 16, outAt: 170, inAt: 4,
                        status: .played, highlighted: true, createdAt: ms(11), updatedAt: ms(20)),
                WebLink(id: "ln:x1", from: "local:abc", to: "am:101", kind: .mashup, createdAt: ms(12)),
            ],
            sets: [
                WebSet(id: "set:fri", name: "Friday", items: [
                    WebSetItem(id: "i1", trackId: "am:101"),
                    WebSetItem(id: "i2", trackId: "am:202", note: "Ride the break"),
                    WebSetItem(id: "i3", trackId: "local:abc"),
                ], notes: "Warm room", targetMinutes: 60, createdAt: ms(30), updatedAt: ms(31)),
            ],
            ideas: [
                WebIdea(id: "idea:1", text: "Dig into Glass Harbor remixes", kind: .note, createdAt: ms(40), source: "Note 1"),
                WebIdea(id: "idea:2", text: "Mystery Artist", kind: .artist, createdAt: ms(41)),
            ]
        )
    }

    static func data(_ bundle: WebBundle = bundle()) throws -> Data {
        try JSONEncoder().encode(bundle)
    }

    /// The repository root, found from this file: Packages/StarhopStore/Tests/StarhopStoreTests/<file>.
    static let repoRoot: URL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // StarhopStoreTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // StarhopStore
        .deletingLastPathComponent() // Packages
        .deletingLastPathComponent() // the repository root

    /// Nick's real starter library. Personal and gitignored, so it's only there on his machine.
    static let realLibrary = repoRoot.appending(path: "DJ notes.segue.json")
    /// The same library with the web analyzer's preview estimates (M0 step 5), if it's been made.
    static let enrichedLibrary = repoRoot.appending(path: "DJ notes.enriched.segue.json")

    static func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }
}
