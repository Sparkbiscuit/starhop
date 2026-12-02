#if canImport(AppKit)
import Foundation
import Testing

/// Writes the synthetic screenshots and `expected.json` into Fixtures/, next to this file. Off unless
/// `STARHOP_WRITE_SCREENSHOT_FIXTURES=1`:
///
///     STARHOP_WRITE_SCREENSHOT_FIXTURES=1 swift test --package-path Packages/StarhopSources --filter ScreenshotFixtureWriter
@Suite("Screenshot fixtures")
struct ScreenshotFixtureWriter {
    static let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "Fixtures")

    @Test(
        "Draw the fixtures",
        .enabled(if: ProcessInfo.processInfo.environment["STARHOP_WRITE_SCREENSHOT_FIXTURES"] == "1")
    )
    func write() throws {
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        var fixtures: [ScreenshotFixtures.Fixture] = []
        for drawn in ScreenshotFixtures.make() {
            var fixture = drawn.fixture
            for (index, canvas) in drawn.images.enumerated() {
                let suffix = drawn.imageSuffixes?[index] ?? (drawn.images.count == 1 ? "" : "-\(index + 1)")
                let name = "\(fixture.name)\(suffix).png"
                let data = canvas.png()
                try data.write(to: Self.folder.appending(path: name))
                fixture.images.append(name)
                #expect(data.count < 300_000, "\(name) is \(data.count / 1000) KB")
            }
            fixtures.append(fixture)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try (encoder.encode(fixtures) + Data("\n".utf8)).write(to: Self.folder.appending(path: "expected.json"))
    }
}
#endif
