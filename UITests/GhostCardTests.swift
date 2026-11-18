import XCTest

/// Ghost cards (docs/design/usability-1.md, 7): a song with no transitions, in One Song, shows the songs the
/// mix check suggests beside "Add Before…" and "Add Next…", and a tap on one saves that transition and opens
/// it, as picking the song in the Song Picker would (a sheet on iPhone, the inspector on iPad).
///
/// Afterhours Tram is one of `-StarhopDemoKeyless`'s songs (8B, 128 BPM, no transitions), added to Nick's
/// library; `pending` keeps the backfill off the network.
final class GhostCardTests: StarhopUITestCase {
    private static let song = "Afterhours Tram"

    private func ghosts(_ app: XCUIApplication, _ side: String) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "suggestion.\(side)."))
    }

    @MainActor
    func testLonelySongShowsGhostsAndATapOpensTheTransition() throws {
        let app = try launch(.nicks, "-StarhopDemoKeyless", "pending", "-StarhopFocus", Self.song)
        waitForMap(app, around: Self.song)
        let next = ghosts(app, "after"), before = ghosts(app, "before")
        XCTAssertTrue(next.firstMatch.waitForExistence(timeout: 10), "no ghost after \(Self.song)")
        XCTAssertTrue(before.firstMatch.exists, "no ghost before \(Self.song)")
        // Three a side on iPad, two on iPhone in portrait.
        let most = isPad ? 3 : 2
        XCTAssertTrue((1...most).contains(next.count), "\(next.count) ghosts after")
        XCTAssertTrue((1...most).contains(before.count), "\(before.count) ghosts before")

        // Each reads as a suggestion, with its verdict, and says what a tap does.
        for ghost in next.allElementsBoundByIndex {
            XCTAssertTrue(ghost.label.hasPrefix("Suggested next: "), "a ghost after reads \(ghost.label)")
        }
        for ghost in before.allElementsBoundByIndex {
            XCTAssertTrue(ghost.label.hasPrefix("Suggested before: "), "a ghost before reads \(ghost.label)")
        }
        let verdicts = ["Should work.", "Needs a trick", "Worth a try."]
        for ghost in next.allElementsBoundByIndex + before.allElementsBoundByIndex {
            XCTAssertTrue(verdicts.contains { ghost.label.contains($0) }, "no verdict in \(ghost.label)")
        }
        // The two sides offer different songs.
        func songs(_ query: XCUIElementQuery, _ side: String) -> Set<String> {
            Set(query.allElementsBoundByIndex.map { String($0.identifier.dropFirst("suggestion.\(side).".count)) })
        }
        XCTAssertTrue(songs(next, "after").isDisjoint(with: songs(before, "before")), "a song is offered on both sides")

        // Nothing overlaps: the focus card, the two add slots and the ghosts, all whole in the window.
        let screen = try screen(app)
        let focus = try XCTUnwrap(
            screen.elements.first { $0.type == .button && $0.label.hasPrefix(Self.song + ", ") }, "the focus card"
        )
        let slots = screen.elements.filter { $0.type == .button && ["Add Next…", "Add Before…"].contains($0.label) }
        XCTAssertEqual(slots.count, 2, "both add slots show")
        let cards = screen.elements.filter { $0.type == .button && $0.identifier.hasPrefix("suggestion.") }
        XCTAssertEqual(cards.count, next.count + before.count)
        let pieces = [("the focus card", focus.frame)] + slots.map { ($0.label, $0.frame) } + cards.map { ($0.identifier, $0.frame) }
        // On iPhone the view control floats over the map's foot: nothing of the lonely song's goes under it.
        let control = screen.elements.first { $0.identifier == "starMap.view" && $0.type == .segmentedControl }
        for (i, a) in pieces.enumerated() {
            XCTAssertTrue(screen.window.contains(a.1), "\(a.0) runs off the window: \(a.1)")
            for b in pieces[(i + 1)...] {
                XCTAssertFalse(a.1.intersects(b.1), "\(a.0) \(a.1) overlaps \(b.0) \(b.1)")
            }
            if !isPad, let control {
                XCTAssertFalse(a.1.insetBy(dx: 0, dy: -4).intersects(control.frame), "\(a.0) \(a.1) meets the view control \(control.frame)")
            }
        }
        attachShot("ghost-cards")

        // A tap saves the transition and opens it.
        let first = next.firstMatch
        let picked = first.label.dropFirst("Suggested next: ".count).components(separatedBy: " by ").first ?? ""
        first.tap()
        waitForTransitionEditor(app)
        attachShot("ghost-tapped")
        if !isPad {
            app.buttons["Done"].firstMatch.tap()
            pause(1.5)
        }
        // The song has a transition now: the ghosts go, and the picked song is a card after it.
        XCTAssertFalse(ghosts(app, "after").firstMatch.exists, "the ghosts should go once the song has a transition")
        XCTAssertFalse(ghosts(app, "before").firstMatch.exists, "the ghosts should go once the song has a transition")
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", picked + ", ")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 5), "\(picked) should be on the map after \(Self.song)")
        XCTAssertTrue(card.label.contains("After \(Self.song)"), "its card reads \(card.label)")
    }
}
