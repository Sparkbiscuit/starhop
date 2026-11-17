import Testing
@testable import StarhopCore

@Suite("Notes: the key a song is played in")
struct PlayedKeyTests {
    @Test("\"in Gflat\" after a link plays the second song in G flat major (2B)")
    func gFlat() throws {
        let parsed = NotesParser.parse("Brand new Chanel slayyyter > Wasted tiesto in Gflat")
        let link = try #require(parsed.links.first)
        let key = try #require(link.playedKey)
        #expect(key == MusicalKey(tonic: 6, mode: .major))
        #expect(Camelot.toCamelot(key).code == "2B")
    }

    @Test("A link with no key note has none")
    func none() throws {
        let link = try #require(NotesParser.parse("Ritual > Saving Up").links.first)
        #expect(link.playedKey == nil)
    }
}
