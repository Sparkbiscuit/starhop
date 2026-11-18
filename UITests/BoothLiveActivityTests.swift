import XCTest

/// Booth's Live Activity (docs/design/booth-live-activity.md, What the gate checks, and the afternoon
/// ruling), on starhop-phone: a night opened by the debug flags, then the app sent home so the Dynamic
/// Island shows it (compact, then expanded by a long press, with Back and Mixed In), then the phone locked
/// so the Lock Screen does. Each step attaches a shot ("phone-live-..."): Up Next proven, untried and none,
/// the night's first song (no Back), Mixed In and Back pressed in the island, and End Night taking the
/// activity away. The iPad shows no Live Activities, so these skip there.
final class BoothLiveActivityTests: StarhopUITestCase {
    @MainActor
    private var springboard: XCUIApplication {
        XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    /// Up Next proven, with cues, a technique and a played key, under a running position (the demo links go
    /// out of the Now one Mixed In leaves). Back and Mixed In both show in the expanded island.
    @MainActor
    func testProven() throws {
        let app = try openNight("-StarhopBoothMixed", "1", "-StarhopBoothDemo", "after", "-StarhopBoothUpNext", "proven")
        waitFor(byID(app, "booth.upNext"), "Booth's Up Next", settle: 2)
        showIsland("proven")
        showLockScreen("proven")
    }

    /// Up Next untried: Could Work's first pick (Needs a trick if there is one), so the hop line is dashed.
    @MainActor
    func testUntried() throws {
        let app = try openNight("-StarhopBoothMixed", "1", "-StarhopBoothUpNext", "predicted")
        waitFor(byID(app, "booth.upNext"), "Booth's Up Next", settle: 2)
        showIsland("untried")
        showLockScreen("untried")
    }

    /// No Up Next: "Pick what's next", headphones in the island, and no Mixed In (Back alone).
    @MainActor
    func testNoUpNext() throws {
        let app = try openNight("-StarhopBoothMixed", "1")
        waitFor(byID(app, "booth.pickNext"), "Pick what's next", settle: 2)
        showIsland("none")
        showLockScreen("none")
    }

    /// The night's first song, with Up Next proven: Mixed In and no Back, since there's nothing to go back to.
    @MainActor
    func testFirstSong() throws {
        let app = try openNight("-StarhopBoothDemo", "YES", "-StarhopBoothUpNext", "proven")
        waitFor(byID(app, "booth.upNext"), "Booth's Up Next", settle: 2)
        showIsland("first")
    }

    /// Mixed In pressed in the expanded island: Up Next is Now, the island says "Pick what's next", and Booth
    /// opened shows the same night. Then Back pressed there: the song is Up Next again.
    @MainActor
    func testPressMixedInThenBack() throws {
        let app = try openNight("-StarhopBoothMixed", "1", "-StarhopBoothDemo", "after", "-StarhopBoothUpNext", "proven")
        let upNext = byID(app, "booth.upNext")
        waitFor(upNext, "Booth's Up Next", settle: 2)
        let nextTitle = title(fromUpNext: upNext.label)
        let nowTitle = title(fromNow: byID(app, "booth.now").label)
        XCUIDevice.shared.press(.home)
        pause(2.5)

        expandIsland()
        attachShot("live-press-before", settle: 0.3)
        let mixedIn = islandButton(startingWith: "Mixed In")
        guard mixedIn.waitForExistence(timeout: 3) else {
            logIslandTree()
            XCTFail("the expanded island's Mixed In isn't in the accessibility tree, so XCUITest can't press it")
            return
        }
        mixedIn.tap()
        pause(2.5)
        attachShot("live-press-mixedin", settle: 0.3)
        expandIsland()
        attachShot("live-press-mixedin-expanded", settle: 0.3)

        // Booth, opened, has the same night: what was Up Next is Now, and nothing's picked.
        app.activate()
        let now = byID(app, "booth.now")
        waitFor(now, "Booth's Now", settle: 1.5)
        XCTAssertTrue(now.label.contains(nextTitle), "Booth's Now is \(nextTitle) after Mixed In in the island: \(now.label)")
        XCTAssertTrue(byID(app, "booth.pickNext").exists, "Booth's Up Next is empty after Mixed In in the island")
        attachShot("live-press-mixedin-booth", settle: 0.3)

        // Back from the island takes it back.
        XCUIDevice.shared.press(.home)
        pause(2.5)
        expandIsland()
        let back = islandButton(startingWith: "Back")
        guard back.waitForExistence(timeout: 3) else {
            logIslandTree()
            XCTFail("the expanded island's Back isn't in the accessibility tree")
            return
        }
        back.tap()
        pause(2.5)
        expandIsland()
        attachShot("live-press-back-expanded", settle: 0.3)
        XCUIDevice.shared.press(.home)
        pause(1)
        app.activate()
        let upNextAgain = byID(app, "booth.upNext")
        waitFor(upNextAgain, "the song mixed in, Up Next again after Back in the island", settle: 1.5)
        XCTAssertTrue(upNextAgain.label.contains(nextTitle), "Up Next is \(nextTitle) again: \(upNextAgain.label)")
        XCTAssertEqual(title(fromNow: byID(app, "booth.now").label), nowTitle, "Booth's Now is back where it was")
        attachShot("live-press-back-booth", settle: 0.3)
    }

    /// End Night takes the activity away at once: the island is empty when the app goes home again.
    @MainActor
    func testEndNight() throws {
        let app = try openNight("-StarhopBoothMixed", "1", "-StarhopBoothUpNext", "yes")
        waitFor(byID(app, "booth.upNext"), "Booth's Up Next", settle: 2)
        XCUIDevice.shared.press(.home)
        pause(2)
        attachShot("live-end-before", settle: 0.5)
        app.activate()
        let end = byID(app, "booth.end")
        waitFor(end, "Booth's End", settle: 1)
        end.tap()
        let endNight = byID(app, "booth.end.endNight")
        waitFor(endNight, "the end sheet")
        endNight.tap()
        XCTAssertTrue(byID(app, "booth.now").waitForNonExistence(timeout: 5), "End Night closes Booth")
        pause(1.5)
        XCUIDevice.shared.press(.home)
        pause(2)
        attachShot("live-end-after", settle: 0.5)
    }

    // MARK: - Steps

    @MainActor
    private func openNight(_ arguments: String...) throws -> XCUIApplication {
        guard !isPad else { throw XCTSkip("the iPad shows no Live Activities") }
        return try launch(.nicks, arguments: ["-StarhopDemoSet", "YES", "-StarhopBooth", "Longest"] + arguments)
    }

    /// The app goes home, and the island shows the night: compact, then expanded by a long press on it.
    @MainActor
    private func showIsland(_ name: String) {
        XCUIDevice.shared.press(.home)
        pause(2.5)
        attachShot("live-island-compact-\(name)", settle: 0.5)
        expandIsland()
        attachShot("live-island-expanded-\(name)", settle: 0.3)
        XCUIDevice.shared.press(.home)
        pause(1)
    }

    /// A long press on the island, at the top centre.
    @MainActor
    private func expandIsland() {
        let island = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 30))
        island.press(forDuration: 1.2)
        pause(1.5)
    }

    /// A button in the expanded island, by the start of its VoiceOver label ("Mixed In, Wasted", "Back to …").
    @MainActor
    private func islandButton(startingWith prefix: String) -> XCUIElement {
        springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    @MainActor
    private func logIslandTree() {
        let labels = springboard.buttons.allElementsBoundByIndex.prefix(40).map(\.label)
        print("ISLAND: springboard's buttons: \(labels)")
    }

    /// "Up next, Wasted, played in 2B, …" is Booth's Up Next label; the title is its second part.
    private func title(fromUpNext label: String) -> String {
        let parts = label.components(separatedBy: ", ")
        return parts.count > 1 ? parts[1] : label
    }

    /// "Now, Wasted by Kiiara, 2B, …" is Booth's Now label; the title runs to " by ".
    private func title(fromNow label: String) -> String {
        let rest = label.hasPrefix("Now, ") ? String(label.dropFirst(5)) : label
        return rest.components(separatedBy: " by ").first ?? rest
    }

    /// The phone locks, then wakes on the Lock Screen with the night on it; then it's unlocked again so the
    /// next test can launch.
    @MainActor
    private func showLockScreen(_ name: String) {
        let lock = NSSelectorFromString("pressLockButton")
        guard XCUIDevice.shared.responds(to: lock) else {
            print("LOCK: this XCUIDevice can't press the lock button; no Lock Screen shot")
            return
        }
        XCUIDevice.shared.perform(lock)
        pause(2)
        attachShot("live-lock-asleep-\(name)", settle: 0.3)
        XCUIDevice.shared.perform(lock)
        pause(2.5)
        attachShot("live-lock-\(name)", settle: 0.3)
        XCUIDevice.shared.press(.home)
        pause(1.5)
        XCUIDevice.shared.press(.home)
        pause(1)
    }
}
