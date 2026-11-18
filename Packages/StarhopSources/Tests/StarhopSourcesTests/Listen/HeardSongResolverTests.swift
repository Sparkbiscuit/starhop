import Foundation
import StarhopCore
import Synchronization
import Testing
@testable import StarhopSources

/// A catalog that knows a few songs by ID and by ISRC, and counts what it's asked.
final class FakeCatalog: HeardSongCatalog {
    let byID: [String: CatalogCandidate]
    let byISRC: [String: CatalogCandidate]
    let asked = Mutex<[String]>([])

    init(_ songs: [CatalogCandidate] = [], reachable: Bool = true) {
        byID = reachable ? Dictionary(uniqueKeysWithValues: songs.map { ($0.appleMusicId, $0) }) : [:]
        byISRC = reachable ? Dictionary(uniqueKeysWithValues: songs.compactMap { s in s.isrc.map { ($0, s) } }) : [:]
    }

    func song(appleMusicID: String) async -> CatalogCandidate? {
        asked.withLock { $0.append("id:" + appleMusicID) }
        return byID[appleMusicID]
    }

    func resolve(_ reference: ParsedNotes.Reference, isrc: String?) async -> CatalogResolution {
        asked.withLock { $0.append("resolve:" + reference.query + "|" + (isrc ?? "")) }
        if let isrc, let found = byISRC[isrc] {
            return CatalogResolution(reference: reference, choice: found, confidence: .exact, alternatives: [found])
        }
        return CatalogResolution(reference: reference)
    }
}

private let ritualCatalog = CatalogCandidate(
    appleMusicId: "1462299367", title: "Ritual", artist: "Tiësto, Jonas Blue & Rita Ora",
    artworkURL: "https://is1-ssl.mzstatic.com/image/{w}x{h}bb.jpg", previewURL: "https://audio-ssl.itunes.apple.com/p.m4a",
    url: "https://music.apple.com/us/album/ritual/1462299363?i=1462299367", isrc: "NLZ541900255"
)

private func librarySong(_ title: String, _ artist: String, appleMusicID: String? = nil, isrc: String? = nil) -> Song {
    Song(
        id: appleMusicID.map(SongID.appleMusic) ?? SongID.local(), title: title, artist: artist, isrc: isrc,
        appleMusicId: appleMusicID, url: appleMusicID.map { "https://music.apple.com/us/song/\($0)" }
    )
}

@Suite("Listen: the song Shazam named")
struct HeardSongResolverTests {
    let library = [
        librarySong("Wasted", "Tiësto feat. Matthew Koma", appleMusicID: "1440840360", isrc: "NLZ541400123"),
        librarySong("Saving Up", "Dom Dolla", isrc: "AUUM72300456"),
        librarySong("Nanana", "Peggy Gou"),
    ]

    @Test("By Apple Music ID: the library's song, with its Apple Music link, and the catalog isn't asked")
    func libraryByID() async {
        let catalog = FakeCatalog()
        let match = HeardMatch(title: "Wasted (Radio Edit)", artist: "Tiësto", appleMusicID: "1440840360")
        let heard = await HeardSongResolver.resolve(match, library: library, catalog: catalog)
        #expect(heard.isInLibrary)
        #expect(heard.song.id == library[0].id)
        #expect(heard.appleMusicURL?.absoluteString == "https://music.apple.com/us/song/1440840360")
        #expect(catalog.asked.withLock { $0 }.isEmpty)
    }

    @Test("A match with no Apple Music ID finds the library's song by ISRC, and gets no Apple Music link")
    func libraryByISRC() async {
        let match = HeardMatch(title: "Saving Up", artist: "Dom Dolla", isrc: "auum7-23-00456")
        let heard = await HeardSongResolver.resolve(match, library: library, catalog: FakeCatalog())
        #expect(heard.isInLibrary)
        #expect(heard.song.id == library[1].id)
        #expect(heard.appleMusicURL == nil, "no Apple Music ID on either side: no link")
    }

    @Test("With neither ID, by title and artist through the notes matcher")
    func libraryByName() async {
        let match = HeardMatch(title: "Nanana", artist: "Peggy Gou")
        let heard = await HeardSongResolver.resolve(match, library: library, catalog: FakeCatalog())
        #expect(heard.isInLibrary)
        #expect(heard.song.id == library[2].id)
    }

    @Test("Not in the library: the catalog's song, new, with the catalog's link and preview")
    func catalogByID() async {
        let heard = await HeardSongResolver.resolve(ritual, library: library, catalog: FakeCatalog([ritualCatalog]))
        #expect(!heard.isInLibrary)
        #expect(heard.song.id == "am:1462299367")
        #expect(heard.song.previewURL == ritualCatalog.previewURL)
        #expect(heard.song.origin?.kind == .search)
        #expect(heard.appleMusicURL?.absoluteString == ritualCatalog.url)
    }

    @Test("The catalog can't be asked: Shazam's own words under the Apple Music ID, with Shazam's link")
    func catalogUnreachable() async {
        let heard = await HeardSongResolver.resolve(ritual, library: library, catalog: FakeCatalog([ritualCatalog], reachable: false))
        #expect(!heard.isInLibrary)
        #expect(heard.song.id == "am:1462299367")
        #expect(heard.song.title == "Ritual")
        #expect(heard.song.isrc == "NLZ541900255")
        #expect(heard.appleMusicURL == ritual.appleMusicURL)
    }

    @Test("No Apple Music ID, but the catalog has its ISRC: the catalog's song, linked")
    func catalogByISRC() async {
        let match = HeardMatch(title: "Ritual", artist: "Tiësto", isrc: "NLZ541900255")
        let catalog = FakeCatalog([ritualCatalog])
        let heard = await HeardSongResolver.resolve(match, library: library, catalog: catalog)
        #expect(heard.song.id == "am:1462299367")
        #expect(heard.appleMusicURL?.absoluteString == ritualCatalog.url)
        #expect(catalog.asked.withLock { $0 } == ["resolve:Ritual Tiësto|NLZ541900255"])
    }

    @Test("No Apple Music ID and nothing in the catalog: a new song by ISRC, no link")
    func shazamOnlyWithISRC() async {
        let match = HeardMatch(title: "Unreleased Edit", artist: "Some DJ", isrc: "GB-XYZ-24-00001")
        let heard = await HeardSongResolver.resolve(match, library: library, catalog: FakeCatalog())
        #expect(!heard.isInLibrary)
        #expect(heard.song.id == "isrc:GBXYZ2400001")
        #expect(heard.song.origin?.kind == .manual)
        #expect(heard.appleMusicURL == nil)
    }

    @Test("Neither ID nor a catalog song: a placeholder song in Shazam's words")
    func shazamOnly() async {
        let match = HeardMatch(title: "Bootleg", artist: "Nobody")
        let heard = await HeardSongResolver.resolve(match, library: library, catalog: FakeCatalog())
        #expect(heard.song.id.hasPrefix("local:"))
        #expect(heard.song.title == "Bootleg")
        #expect(heard.appleMusicURL == nil)
    }

    @Test("The catalog's ISRC finds a library song Shazam's ID didn't")
    func catalogFindsLibrarySong() async {
        let have = librarySong("Ritual (Extended)", "Tiësto", isrc: "NLZ541900255")
        let match = HeardMatch(title: "Something Else", artist: "Other", appleMusicID: "1462299367")
        let heard = await HeardSongResolver.resolve(match, library: [have], catalog: FakeCatalog([ritualCatalog]))
        #expect(heard.isInLibrary)
        #expect(heard.song.id == have.id)
    }

    @Test("A deleted song isn't found")
    func deletedSong() async {
        var gone = library[0]
        gone.deletedAt = Date()
        #expect(HeardSongResolver.librarySong(for: HeardMatch(title: "Wasted", artist: "Tiësto", appleMusicID: "1440840360"), in: [gone]) == nil)
    }
}
