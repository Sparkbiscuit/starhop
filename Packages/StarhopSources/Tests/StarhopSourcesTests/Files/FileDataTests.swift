import Darwin
import Foundation
import Testing
@testable import StarhopSources

@Suite("Reading a picked file")
struct FileDataTests {
    private func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "FileDataTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test("A file reads whole")
    func reads() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "Friday.starhop.json")
        let bytes = Data("{\"app\":\"starhop\"}".utf8)
        try bytes.write(to: url)
        #expect(await FileData.read(url, within: .seconds(10)) == bytes)
    }

    @Test("A missing file is nil")
    func missing() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        #expect(await FileData.read(dir.appending(path: "gone.json"), within: .seconds(10)) == nil)
    }

    /// A file that never answers, as one in iCloud Drive that won't download or on a drive that stopped
    /// answering: a FIFO with no writer, whose open blocks until one comes. The backup's read had no limit, so
    /// Open Backup sat on "Reading the file…" for good, with no Cancel.
    @Test("A file that never answers gives up at the limit")
    func neverAnswers() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "Stuck.starhop.json")
        #expect(mkfifo(url.path, 0o600) == 0)
        let start = ContinuousClock.now
        let data = await FileData.read(url, within: .milliseconds(300))
        let waited = ContinuousClock.now - start
        // Let the blocked read go: a writer opens and closes the FIFO, so its open returns.
        let writer = open(url.path, O_WRONLY | O_NONBLOCK)
        if writer >= 0 { close(writer) }
        #expect(data == nil)
        #expect(waited < .seconds(5))
    }
}
