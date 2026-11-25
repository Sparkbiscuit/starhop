import Foundation
import Testing
@testable import StarhopCore

/// The temporary folders exports are written into, and the sweep that clears the old ones.
@Suite("Export scratch folders: swept by the age in their names, and nothing else touched")
struct ExportScratchTests {
    let now = Date(timeIntervalSince1970: 1_795_000_000)

    private func parent() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-scratch-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// A folder named for an export made `age` seconds before `now`, with a file in it.
    @discardableResult
    private func export(in parent: URL, age: TimeInterval, file: String = "Starhop backup.starhop.json") throws -> String {
        let name = ExportScratch.folderName(at: now.addingTimeInterval(-age))
        let folder = parent.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: folder.appending(path: file))
        return name
    }

    private func contents(_ parent: URL) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: parent.path)) ?? []).sorted()
    }

    @Test("A folder's name carries the second it was made and a UUID, and reads back")
    func names() throws {
        let id = UUID()
        let name = ExportScratch.folderName(at: now, id: id)
        #expect(name == "1795000000-\(id.uuidString)")
        #expect(ExportScratch.madeAt(folderNamed: name) == now)
        // Names that aren't ours say nothing.
        for other in ["", "-", "abc", "1795000000", "1795000000-", "1795000000-not-a-uuid", "-1-\(id.uuidString)", "x-\(id.uuidString)",
                      id.uuidString, "djay-import", ".DS_Store"] {
            #expect(ExportScratch.madeAt(folderNamed: other) == nil, "\(other)")
        }
    }

    @Test("A sweep removes the folders more than a day old, and keeps the new ones")
    func sweepsByAge() throws {
        let parent = try parent()
        defer { try? FileManager.default.removeItem(at: parent) }
        let twoDays = try export(in: parent, age: 2 * 86_400)
        let justOver = try export(in: parent, age: 86_401)
        let anHour = try export(in: parent, age: 3_600)
        let justNow = try export(in: parent, age: 0)
        let removed = ExportScratch.sweep(in: parent, now: now)
        #expect(removed == 2)
        #expect(contents(parent) == [anHour, justNow].sorted())
        #expect(!contents(parent).contains(twoDays) && !contents(parent).contains(justOver))
        // The files inside the old folders went with them; the new folders keep theirs.
        #expect(FileManager.default.fileExists(atPath: parent.appending(path: anHour).appending(path: "Starhop backup.starhop.json").path))
    }

    @Test("Anything that isn't an export folder stays: other names, plain files, a folder from the future")
    func leavesTheRest() throws {
        let parent = try parent()
        defer { try? FileManager.default.removeItem(at: parent) }
        try FileManager.default.createDirectory(at: parent.appending(path: "djay-import"), withIntermediateDirectories: true)
        try Data().write(to: parent.appending(path: ".DS_Store"))
        // A file named like an old export folder isn't a folder.
        let fileLike = ExportScratch.folderName(at: now.addingTimeInterval(-5 * 86_400))
        try Data("x".utf8).write(to: parent.appending(path: fileLike))
        // A folder from a clock that was set forward and back.
        let future = try export(in: parent, age: -3 * 86_400)
        #expect(ExportScratch.sweep(in: parent, now: now) == 0)
        #expect(contents(parent) == ["djay-import", ".DS_Store", fileLike, future].sorted())
    }

    @Test("A parent that isn't there, or is empty, is nothing to sweep")
    func missingParent() throws {
        let nowhere = FileManager.default.temporaryDirectory.appending(path: "starhop-none-\(UUID().uuidString)")
        #expect(ExportScratch.sweep(in: nowhere, now: now) == 0)
        let empty = try parent()
        defer { try? FileManager.default.removeItem(at: empty) }
        #expect(ExportScratch.sweep(in: empty, now: now) == 0)
    }

    @Test("The age is a parameter: with a shorter life, an hour-old folder goes")
    func lifetimeParameter() throws {
        let parent = try parent()
        defer { try? FileManager.default.removeItem(at: parent) }
        try export(in: parent, age: 7_200)
        let fresh = try export(in: parent, age: 60)
        #expect(ExportScratch.sweep(in: parent, olderThan: 3_600, now: now) == 1)
        #expect(contents(parent) == [fresh])
        #expect(ExportScratch.lifetime == 86_400)
    }
}
