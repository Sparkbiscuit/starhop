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

    /// Every link reads back as itself from its URL, an ID with a space, a slash and a question mark too.
    func testEveryLinkRoundTrips() {
        let links: [StarhopLink] = [.jot, .booth, .map, .song("a b/c?d"), .transition("t-1")]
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
