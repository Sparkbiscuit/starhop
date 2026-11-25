import Foundation
import Testing
@testable import StarhopCore

@Suite("Atomic file writes: a reader never meets a half written file")
struct AtomicFileWriteTests {
    private func folder() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-atomic-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private struct Failure: Error {}

    @Test("The file appears whole, with no temporary file left beside it, and replaces an old one")
    func writesAndReplaces() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "art-1.jpg")
        var sawTemporary: String?
        try AtomicFileWrite.replace(url) { temporary in
            sawTemporary = temporary.lastPathComponent
            // While it's being written the real name isn't there.
            #expect(!FileManager.default.fileExists(atPath: url.path))
            try Data("first".utf8).write(to: temporary)
        }
        #expect(sawTemporary.map(AtomicFileWrite.isTemporary) == true)
        #expect(try Data(contentsOf: url) == Data("first".utf8))
        try AtomicFileWrite.replace(url) { try Data("second".utf8).write(to: $0) }
        #expect(try Data(contentsOf: url) == Data("second".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["art-1.jpg"])
    }

    @Test("A writer that fails leaves what was there, and no temporary file")
    func failureKeepsTheOldFile() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "art-1.jpg")
        try Data("old".utf8).write(to: url)
        #expect(throws: Failure.self) {
            try AtomicFileWrite.replace(url) { temporary in
                try Data("half".utf8).write(to: temporary)
                throw Failure()
            }
        }
        #expect(try Data(contentsOf: url) == Data("old".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["art-1.jpg"])
        // And with nothing there before, a failure leaves nothing at all.
        let fresh = folder.appending(path: "art-2.jpg")
        #expect(throws: Failure.self) {
            try AtomicFileWrite.replace(fresh) { _ in throw Failure() }
        }
        #expect(!FileManager.default.fileExists(atPath: fresh.path))
    }

    @Test("A writer that makes no file is a failure, not an empty success")
    func noFileIsAFailure() throws {
        let folder = try folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "art-1.jpg")
        #expect(throws: (any Error).self) {
            try AtomicFileWrite.replace(url) { _ in }
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }
}
