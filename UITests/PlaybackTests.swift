import XCTest

/// Full songs for Apple Music subscribers (docs/plans/sprint-2026-11-17.md, item C), on starhop-phone and
/// starhop-ipad. The simulator can't play catalog songs, so these use the stand-in subscriber player
/// (`-StarhopFakeFullSongs`, no sound): the bar's times and scrubber, the cue in the transition editor, and
/// the fallback to the preview when MusicKit throws or never answers. The real thing is checked on a phone.
final class PlaybackTests: StarhopUITestCase {
    /// A whole song: the bar's play/pause says Pause (not Pause Preview), the scrubber is there, starts where
    /// asked, and a tap on its line moves the song there; the bar passes the audit.
    @MainActor
    func testFullSongBar() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopPlay", "Wasted",
                             "-StarhopFakeFullSongs", "play", "-StarhopPlayFrom", "72")
        let position = byID(app, "player.position")
        waitFor(position, "the full song's scrubber", settle: 1)
        XCTAssertEqual(byID(app, "player.playPause").label, "Pause", "play/pause on a whole song")
        let start = position.value as? String ?? ""
        XCTAssertTrue(start.hasPrefix("1 minute, 1"), "the song starts 72 seconds in; the scrubber reads \(start)")
        // Wasted is 3:10; 60% across the row is about two thirds along the line, past two minutes.
        position.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.5)).tap()
        pause(1)
        let moved = position.value as? String ?? ""
        XCTAssertTrue(moved.hasPrefix("2 minutes"), "a tap two thirds along; it reads \(moved)")
        // As the Library's own audit: its clipping is DynamicTypeTests' to check at AX5.
        try audit(app, "the player with a whole song", known: isPad ? [.libraryTable, .sidebar] : [], checkedAtAX5: true)
    }

    /// MusicKit never answers: within the time limit the preview plays instead, and the bar isn't left
    /// loading.
    @MainActor
    func testHangFallsBackToThePreview() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopPlay", "Wasted", "-StarhopFakeFullSongs", "hang")
        let playPause = byID(app, "player.playPause")
        waitFor(playPause, "the player bar", settle: 0)
        let preview = NSPredicate(format: "label == 'Pause Preview'")
        let fellBack = expectation(for: preview, evaluatedWith: playPause)
        wait(for: [fellBack], timeout: 15)
        XCTAssertFalse(byID(app, "player.position").exists, "a preview has no scrubber")
    }

    /// MusicKit throws: the preview plays at once.
    @MainActor
    func testFailureFallsBackToThePreview() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopPlay", "Wasted", "-StarhopFakeFullSongs", "fail")
        let playPause = byID(app, "player.playPause")
        waitFor(playPause, "the player bar", settle: 0)
        let fellBack = expectation(for: NSPredicate(format: "label == 'Pause Preview'"), evaluatedWith: playPause)
        wait(for: [fellBack], timeout: 6)
        XCTAssertFalse(byID(app, "player.position").exists, "a preview has no scrubber")
    }

    /// MusicKit says yes and never plays (the phones' stuck-at-0:00 bug): after a few seconds the preview plays
    /// instead, and the bar never settles into a whole song that isn't playing.
    @MainActor
    func testStallFallsBackToThePreview() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopPlay", "Wasted", "-StarhopFakeFullSongs", "stall")
        let playPause = byID(app, "player.playPause")
        waitFor(playPause, "the player bar", settle: 0)
        let fellBack = expectation(for: NSPredicate(format: "label == 'Pause Preview'"), evaluatedWith: playPause)
        wait(for: [fellBack], timeout: 12)
        XCTAssertFalse(byID(app, "player.position").exists, "a preview has no scrubber")
    }

    /// MusicKit's yes doesn't play, the second ask does, and its answer comes after the song is already
    /// playing: the song keeps playing (the late answer once stopped it, back at 0:00).
    @MainActor
    func testLateSecondPlayKeepsPlaying() throws {
        let app = try launch(.nicks, "-StarhopSection", "library", "-StarhopPlay", "Wasted", "-StarhopFakeFullSongs", "late")
        let position = byID(app, "player.position")
        waitFor(position, "the whole song's scrubber", settle: 0, timeout: 10)
        // The second ask answers about 1.5 s after the song starts playing; give it that and more.
        pause(4)
        XCTAssertEqual(byID(app, "player.playPause").label, "Pause", "the whole song still playing after the late answer")
        let before = position.value as? String ?? ""
        pause(2)
        let after = position.value as? String ?? ""
        XCTAssertNotEqual(before, after, "the scrubber moves on: it read \(before), then \(after)")
    }

    /// The transition editor plays the second song from its cue: "Play Ritual from 1:52", then the bar has
    /// the whole song at 1:52 and the row reads "Pause Ritual".
    @MainActor
    func testPlayFromTheCue() throws {
        let app = try launch(.nicks, "-StarhopFakeFullSongs", "play", "-StarhopTransition", "Wasted|Ritual", "-StarhopCueIn", "112")
        let row = byID(app, "transition.cuePlay")
        scrollToCues(app, until: row)
        waitFor(row, "Play Ritual from 1:52 in Cue Points", settle: 1)
        // A no-break space before the time keeps "from 1:52" together when the row wraps.
        XCTAssertEqual(row.label, "Play Ritual from\u{00A0}1:52")
        // No audit here: scrolled to Cue Points, the audit reads plain `.body` text as not scaling and
        // clipped, the Notes header above as much as this row (three runs, 2026-11-17).
        // testCueRowAtTheLargestTextSize checks the row's Dynamic Type itself.
        row.tap()
        let position = byID(app, "player.position")
        XCTAssertTrue(position.waitForExistence(timeout: 5), "the whole song's scrubber after Play from the cue")
        let value = position.value as? String ?? ""
        XCTAssertTrue(value.hasPrefix("1 minute, 5"), "Ritual starts at its cue, 1:52; the scrubber reads \(value)")
        XCTAssertEqual(row.label, "Pause Ritual")
    }

    /// At AX5 the cue's row grows with the text and keeps every word: taller than at the default size, and
    /// its words whole in VoiceOver's label.
    @MainActor
    func testCueRowAtTheLargestTextSize() throws {
        let app = try launch(.nicks, "-StarhopFakeFullSongs", "play", "-StarhopTransition", "Wasted|Ritual", "-StarhopCueIn", "112",
                             largestText: true)
        let row = byID(app, "transition.cuePlay")
        scrollToCues(app, until: row)
        waitFor(row, "Play Ritual from 1:52 at AX5", settle: 1)
        XCTAssertEqual(row.label, "Play Ritual from\u{00A0}1:52")
        XCTAssertGreaterThan(row.frame.height, 60, "the row grows with the text (at the default size it's 44)")
        let words = row.staticTexts.firstMatch
        if words.exists {
            XCTAssertGreaterThan(words.frame.height, 50, "the words take the AX5 size: \(words.frame)")
        }
    }

    /// Previews only: no cue row (a preview can't start at a cue), and no scrubber.
    @MainActor
    func testPreviewsOnlyHasNoCueRow() throws {
        let app = try launch(.nicks, "-StarhopPreviewsOnly", "YES", "-StarhopTransition", "Wasted|Ritual", "-StarhopCueIn", "112")
        waitFor(byID(app, "transition.editor"), "the transition editor", settle: 1)
        // Delete Transition sits under Cue Points: once it's on screen, so is the section.
        let delete = byID(app, "transition.delete")
        scrollToCues(app, until: delete)
        XCTAssertTrue(delete.isHittable, "Delete Transition, under Cue Points, on screen")
        XCTAssertFalse(byID(app, "transition.cuePlay").exists, "Play from the cue shows only with whole songs")
    }

    /// Scrolls the transition editor until `element` is there (Cue Points sits below the fold).
    @MainActor
    private func scrollToCues(_ app: XCUIApplication, until element: XCUIElement) {
        let editor = byID(app, "transition.editor")
        _ = editor.waitForExistence(timeout: 20)
        pause(1)
        for _ in 0..<6 where !element.exists || !element.isHittable {
            editor.swipeUp()
            pause(0.5)
        }
    }

    /// A set's Share menu offers Apple Music Playlist on iPhone and iPad. Not tapped: on the simulator it
    /// would ask for Apple Music.
    @MainActor
    func testShareMenuOffersAppleMusic() throws {
        // The item is left out once Apple Music has been refused (`AppleMusic.canSavePlaylists`), and
        // starhop-phone's Apple Music answer was No from an earlier check (2026-11-17), so the question is put
        // back first: the item shows while it's unasked or allowed.
        XCUIApplication().resetAuthorizationStatus(for: .mediaLibrary)
        let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopSet", "Longest")
        waitFor(byID(app, "set.add.row"), "the set page", settle: 1.5)
        let title = app.navigationBars.firstMatch.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Longest chain")).firstMatch
        waitFor(title, "the set's title menu", settle: 0.4)
        title.tap()
        let share = app.buttons["Share"].firstMatch
        waitFor(share, "Share in the title menu", settle: 0.4, timeout: 5)
        share.tap()
        XCTAssertTrue(app.buttons["Apple Music Playlist"].firstMatch.waitForExistence(timeout: 5), "Apple Music Playlist in Share")
    }
}
