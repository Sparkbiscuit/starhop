import XCTest

/// The set page in Edit mode on iPhone: every song's row gives way to the delete and reorder controls the same
/// way (the art director's second phone pass, 2026-11-24). A song whose line to the next song had a long mix check
/// made its row wider than the room left beside the controls, so the first row's BPM ran into the reorder
/// handle: the line between two songs folds away in Edit mode, but its minimum width stayed.
final class SetEditRowTests: StarhopUITestCase {
    /// The longest chain (its first row was the one that broke) and a set of four songs with no saved
    /// transitions, where each line between holds a different mix check: in Edit mode every row's song
    /// button starts and ends in the same place, and the last row, which has no line under it, is the guide.
    @MainActor
    func testEveryRowShrinksTheSameInEditMode() throws {
        try XCTSkipIf(isPad, "the iPhone's Edit mode")
        for set in ["Longest", "Mix check"] {
            let app = try launch(.nicks, "-StarhopDemoSet", "YES", "-StarhopDemoMixSet", "YES", "-StarhopSet", set)
            waitFor(setRows(app).firstMatch, "the \(set) set page", settle: 2)
            // On an iPhone on iOS 26, Edit is in the title's menu (the AD's call, 2026-12-05).
            tapSetEdit(app, title: set == "Longest" ? "Longest chain" : set)
            pause(1.5)
            attachShot("set-edit-rows-\(set.lowercased().replacingOccurrences(of: " ", with: "-"))")
            let frames = setRows(app).allElementsBoundByIndex.prefix(4).map(\.frame)
            XCTAssertEqual(frames.count, 4, "\(set): four songs")
            guard let last = frames.last else { return }
            let described = frames.map { "x \(Int($0.minX)) w \(Int($0.width))" }.joined(separator: ", ")
            XCTAssertTrue(
                frames.allSatisfy { abs($0.minX - last.minX) < 1 && abs($0.width - last.width) < 1 },
                "\(set): the rows aren't laid out alike in Edit mode: \(described)"
            )
            app.terminate()
        }
    }
}
