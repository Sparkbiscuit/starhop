import XCTest

/// `StarhopLink` itself (Widgets/Shared/StarhopLink.swift, which this bundle compiles too): each link's URL,
/// and the URL read back. No launch, so these run in the test runner alone, in a moment. The links' trip
/// through the app is `JotAnywhereTests`.
final class StarhopLinkTests: XCTestCase {
    /// The Home Screen widget's Booth row and Booth's Live Activity open exactly this.
    func testBoothLink() throws {
        XCTAssertEqual(StarhopLink.booth.url.absoluteString, "starhop://booth")
        XCTAssertEqual(StarhopLink(url: try XCTUnwrap(URL(string: "starhop://booth"))), .booth)
        XCTAssertEqual(StarhopLink(string: "STARHOP://Booth"), .booth, "scheme and host in any case")
    }

    /// The Home Screen widget's Star Map row.
    func testMapLink() throws {
        XCTAssertEqual(StarhopLink.map.url.absoluteString, "starhop://map")
        XCTAssertEqual(StarhopLink(url: try XCTUnwrap(URL(string: "starhop://map"))), .map)
        XCTAssertEqual(StarhopLink(string: "starhop://MAP"), .map)
    }

    /// The Listen control opens exactly this (docs/design/listen.md), and Try Next's empty state Add Songs.
    func testListenAndImportLinks() throws {
        XCTAssertEqual(StarhopLink.listen.url.absoluteString, "starhop://listen")
        XCTAssertEqual(StarhopLink(string: "starhop://listen"), .listen)
        XCTAssertEqual(StarhopLink.addSongs.url.absoluteString, "starhop://import")
        XCTAssertEqual(StarhopLink(string: "starhop://Import"), .addSongs)
    }

    /// A share link (docs/design/share-links.md) comes through as itself, on either host, with or without the
    /// trailing slash; another page on the site, or another site, doesn't.
    func testShareLink() throws {
        let url = try XCTUnwrap(URL(string: "https://christoforakis.com/starhop/s#v1.abc"))
        XCTAssertEqual(StarhopLink(url: url), .shared(url))
        XCTAssertEqual(StarhopLink.shared(url).url, url)
        XCTAssertNotNil(StarhopLink(string: "https://www.christoforakis.com/starhop/s/#v1.abc"))
        XCTAssertNil(StarhopLink(string: "https://christoforakis.com/starhop/#v1.abc"))
        XCTAssertNil(StarhopLink(string: "https://christoforakis.com/starhop/sets#v1.abc"))
        XCTAssertNil(StarhopLink(string: "https://example.com/starhop/s#v1.abc"))
    }

    /// The Mac About panel's See Plans.
    func testPlansLink() throws {
        XCTAssertEqual(StarhopLink.plans.url.absoluteString, "starhop://plans")
        XCTAssertEqual(StarhopLink(string: "starhop://Plans"), .plans)
    }

    /// Try Next's pair: Jot with both songs, `starhop://jot?from=&into=`. Half a pair is plain Jot.
    func testJotPairLink() throws {
        let pair = StarhopLink.jotPair(from: "a", into: "b")
        XCTAssertEqual(pair.url.absoluteString, "starhop://jot?from=a&into=b")
        XCTAssertEqual(StarhopLink(string: "starhop://jot?into=b&from=a"), pair, "in either order")
        XCTAssertEqual(StarhopLink(string: "starhop://jot?from=a"), .jot)
        XCTAssertEqual(StarhopLink(string: "starhop://jot?from=a&into="), .jot)
    }

    /// Every link reads back as itself from its URL, an ID with a space, a slash and a question mark too.
    func testEveryLinkRoundTrips() {
        let links: [StarhopLink] = [
            .jot, .jotPair(from: "a b/c?d", into: "e f/g?h"), .booth, .listen, .map, .addSongs, .plans, .song("a b/c?d"),
            .transition("t-1"),
        ]
        for link in links {
            XCTAssertEqual(StarhopLink(url: link.url), link, link.url.absoluteString)
        }
        XCTAssertEqual(StarhopLink.jot.url.absoluteString, "starhop://jot")
    }

    /// Anything else names nothing: another scheme, an unknown host, a song with no ID.
    func testOtherURLsAreNotLinks() {
        for string in ["https://booth", "starhop://add", "starhop://", "starhop://song", "starhop://song?id=", "booth"] {
            XCTAssertNil(StarhopLink(string: string), string)
        }
    }
}
