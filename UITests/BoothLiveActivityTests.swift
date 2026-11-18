import XCTest

/// Booth's Live Activity (docs/design/booth-live-activity.md, What the gate checks), on starhop-phone: a
/// night opened by the debug flags, then the app sent home so the Dynamic Island shows it (compact, then
/// expanded by a long press), then the phone locked so the Lock Screen does. Each step attaches a shot
/// ("phone-live-..."): Up Next proven, untried, and none, and End Night taking it away. The iPad shows no
/// Live Activities, so these skip there.
final class BoothLiveActivityTests: StarhopUITestCase {
    @MainActor
    private var springboard: XCUIApplication {
        XCUIApplication(bundleIdentifier: "com.apple.springboard")
    }

    /// Up Next proven, with cues, a technique and a played key, under a running position (the demo links go
    /// out of the Now one Mixed In leaves).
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

    /// No Up Next: "Pick what's next", and headphones in the island.
    @MainActor
    func testNoUpNext() throws {
        let app = try openNight("-StarhopBoothMixed", "1")
        waitFor(byID(app, "booth.pickNext"), "Pick what's next", settle: 2)
        showIsland("none")
        showLockScreen("none")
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
        let island = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: 30))
        island.press(forDuration: 1.2)
        pause(1.5)
        attachShot("live-island-expanded-\(name)", settle: 0.3)
        XCUIDevice.shared.press(.home)
        pause(1)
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
