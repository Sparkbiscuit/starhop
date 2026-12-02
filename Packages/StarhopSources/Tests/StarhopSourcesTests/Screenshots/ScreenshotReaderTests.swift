import CoreGraphics
import Foundation
import StarhopCore
import Testing
@testable import StarhopSources

/// `ScreenshotReader` on the synthetic screenshots in Fixtures/ (`ScreenshotFixtures`): every row the
/// screen shows is found exactly or nearly, and nothing that isn't a row gets through.
@Suite("Reading screenshots", .serialized)
struct ScreenshotReaderTests {
    struct Score {
        var name = ""
        var expected = 0
        var exact = 0
        var near = 0
        var nearLines: [String] = []
        var missed: [String] = []
        var junk: [String] = []
        var bpmKeyExpected = 0
        var bpmRead = 0
        var keyRead = 0
        var seconds = 0.0
    }

    static let folder = Bundle.module.url(forResource: "Fixtures", withExtension: nil)!

    static func fixtures() throws -> [ScreenshotFixtures.Fixture] {
        try JSONDecoder().decode([ScreenshotFixtures.Fixture].self, from: Data(contentsOf: folder.appending(path: "expected.json")))
    }

    static func image(_ name: String) throws -> CGImage {
        try #require(ScreenshotReader.image(from: Data(contentsOf: folder.appending(path: name))))
    }

    /// Reads one fixture and scores it: each expected row takes the closest unclaimed line; the same text
    /// is exact, a few letters off (an edit in eight, or two) is near, further is missed. Lines left
    /// unclaimed are junk.
    static func score(_ fixture: ScreenshotFixtures.Fixture) async throws -> (Score, ScreenshotSongs) {
        let images = try fixture.images.map(image)
        let start = Date()
        let songs = try await ScreenshotReader().read(images)
        var score = Score(name: fixture.name, expected: fixture.rows.count, seconds: Date().timeIntervalSince(start))
        var unclaimed = Array(songs.songs.indices)
        for row in fixture.rows {
            let best = unclaimed.min { editDistance(songs.songs[$0].line, row.line) < editDistance(songs.songs[$1].line, row.line) }
            guard let best else {
                score.missed.append(row.line)
                continue
            }
            let song = songs.songs[best]
            let distance = editDistance(song.line, row.line)
            if distance == 0 {
                score.exact += 1
            } else if distance <= max(2, row.line.count / 8) {
                score.near += 1
                score.nearLines.append("\(song.line) for \(row.line)")
            } else {
                score.missed.append(row.line)
                continue
            }
            unclaimed.removeAll { $0 == best }
            if let bpm = row.bpm, let key = row.key {
                score.bpmKeyExpected += 1
                if song.bpm == Double(bpm) { score.bpmRead += 1 }
                if song.key == ScreenshotText.key(key) { score.keyRead += 1 }
            }
        }
        score.junk = unclaimed.map { songs.songs[$0].line }
        return (score, songs)
    }

    @Test("Every layout: at least 95% of rows exact or near, and no chrome")
    func readsTheFixtures() async throws {
        var scores: [Score] = []
        for fixture in try Self.fixtures() {
            let (score, songs) = try await Self.score(fixture)
            scores.append(score)
            for song in songs.songs where song.isDoubtful {
                print("  doubtful in \(fixture.name): \(song.line) (\(String(format: "%.2f", song.confidence)))")
            }
        }
        print(Self.table(scores))
        let expected = scores.map(\.expected).reduce(0, +)
        let found = scores.map { $0.exact + $0.near }.reduce(0, +)
        #expect(Double(found) >= Double(expected) * 0.95, "\(found) of \(expected) rows found")
        for score in scores {
            #expect(score.junk.isEmpty, "\(score.name) let through \(score.junk)")
            #expect(Double(score.exact + score.near) >= Double(score.expected) * 0.9, "\(score.name) missed \(score.missed)")
            #expect(score.bpmRead == score.bpmKeyExpected, "\(score.name) read \(score.bpmRead) of \(score.bpmKeyExpected) BPMs")
            // Vision passes over a key that's one letter on its own ("A"), so a few go unread.
            #expect(Double(score.keyRead) >= Double(score.bpmKeyExpected) * 0.85, "\(score.name) read \(score.keyRead) of \(score.bpmKeyExpected) keys")
        }
    }

    static func table(_ scores: [Score]) -> String {
        var lines = [
            "| Fixture | Rows | Exact | Near | Missed | Junk | BPM | Key | Seconds |",
            "|---|---|---|---|---|---|---|---|---|",
        ]
        for s in scores {
            let bpm = s.bpmKeyExpected > 0 ? "\(s.bpmRead) of \(s.bpmKeyExpected)" : "none shown"
            let key = s.bpmKeyExpected > 0 ? "\(s.keyRead) of \(s.bpmKeyExpected)" : "none shown"
            lines.append("| \(s.name) | \(s.expected) | \(s.exact) | \(s.near) | \(s.missed.count) | \(s.junk.count) | \(bpm) | \(key) | \(String(format: "%.2f", s.seconds)) |")
        }
        let total = scores.reduce(into: Score()) { total, s in
            total.expected += s.expected
            total.exact += s.exact
            total.near += s.near
            total.missed += s.missed
            total.junk += s.junk
            total.bpmKeyExpected += s.bpmKeyExpected
            total.bpmRead += s.bpmRead
            total.keyRead += s.keyRead
        }
        lines.append(
            "| All | \(total.expected) | \(total.exact) | \(total.near) | \(total.missed.count) | \(total.junk.count) "
                + "| \(total.bpmRead) of \(total.bpmKeyExpected) | \(total.keyRead) of \(total.bpmKeyExpected) | |"
        )
        for s in scores where !s.missed.isEmpty || !s.junk.isEmpty || !s.nearLines.isEmpty {
            lines.append("\(s.name): near \(s.nearLines), missed \(s.missed), junk \(s.junk)")
        }
        return lines.joined(separator: "\n")
    }

    @Test("Two screenshots of one list read each row once, the cut-off row in full")
    func overlap() async throws {
        let fixture = try #require(try Self.fixtures().first { $0.images.count > 1 })
        let (_, songs) = try await Self.score(fixture)
        #expect(songs.songs.map(\.line) == fixture.rows.map(\.line))
        #expect(songs.rowsPerScreenshot.count == 2)
    }
}

@Suite("Screenshot rows and lines")
struct ScreenshotLineTests {
    func row(_ title: String, _ artist: String?, confidence: Double = 1) -> ScreenshotRow {
        ScreenshotRow(title: title, artist: artist, textConfidence: confidence)
    }

    @Test("Overlapping screenshots: the shared rows once, a cut-off row replaced by its full reading")
    func join() {
        let first = [row("Lantern Road", "Mira Vale"), row("Night Bus Home", "Odd Harbour"), row("Copper Skyline", "Lumen Hall"), row("Neon Fjord", nil)]
        let second = [row("Night Bus Home", "Odd Harbour"), row("Copper Skylne", "Lumen Hall"), row("Neon Fjord", "Pelle Kvist"), row("Ölfeld", "Björn Ahlqvist")]
        let songs = ScreenshotSongs(pages: [first, second])
        #expect(songs.songs.map(\.line) == [
            "Lantern Road - Mira Vale", "Night Bus Home - Odd Harbour", "Copper Skyline - Lumen Hall",
            "Neon Fjord - Pelle Kvist", "Ölfeld - Björn Ahlqvist",
        ])
        #expect(songs.rowsPerScreenshot == [4, 4])
    }

    @Test("Screenshots that don't overlap are read one after the other; a repeat inside one list stays")
    func noOverlap() {
        let songs = ScreenshotSongs(pages: [
            [row("Lantern Road", "Mira Vale"), row("Night Bus Home", "Odd Harbour")],
            [row("Lantern Road", "Mira Vale"), row("Neon Fjord", "Pelle Kvist")],
            [],
        ])
        #expect(songs.songs.count == 4)
        #expect(songs.rowsPerScreenshot == [2, 2, 0])
    }

    @Test("Each line is one song to Paste Notes, never a link or a mashup")
    func lines() {
        let cases: [(String, String?, String)] = [
            ("Lantern Road", "Mira Vale x Odd Harbour", "Lantern Road - Mira Vale & Odd Harbour"),
            ("Man vs. Machine", "Lumen Hall", "Man & Machine - Lumen Hall"),
            ("Night/Morning", "Cass Ondine", "Night & Morning - Cass Ondine"),
            ("Back in Black", "AC/DC", "Back in Black - AC/DC"),
            ("Ritual > Saving Up", "Kasia Wrona", "Ritual Saving Up - Kasia Wrona"),
            ("Why?", "Noor + Ellis", "Why - Noor & Ellis"),
            ("Paper Moons (feat. Ines Okafor)", "Jules Ferrant", "Paper Moons (feat. Ines Okafor) - Jules Ferrant"),
            ("Undertow (Odd Harbour Remix)", nil, "Undertow (Odd Harbour Remix)"),
        ]
        for (title, artist, expected) in cases {
            let line = PasteLine.song(title: title, artist: artist)
            #expect(line == expected)
            let parsed = NotesParser.parse(line)
            #expect(parsed.refs.count == 1, "\(line)")
            #expect(parsed.links.isEmpty, "\(line)")
        }
    }

    @Test("Paste Notes' parse: one reference a song in order, and links only when asked, as ideas with the BPM and key")
    func parsed() {
        var songs = ScreenshotSongs(pages: [[
            row("Night Bus", "Mira Vale"), row("Night Bus Home", "Odd Harbour"), row("Lantern Road", nil), row("Night Bus", "Mira Vale"),
        ]])
        songs.songs[1].bpm = 124
        songs.songs[1].key = "8A"
        #expect(songs.songs[1].noteLine == "Night Bus Home - Odd Harbour (124 BPM, 8A)")
        let plain = songs.parsedNotes(linkInOrder: false)
        #expect(plain.refs.map(\.raw) == ["Night Bus - Mira Vale", "Night Bus Home - Odd Harbour", "Lantern Road"])
        #expect(plain.refs.map(\.titleHint) == ["Night Bus", "Night Bus Home", nil])
        #expect(plain.links.isEmpty)
        #expect(plain.skipped.isEmpty)
        let linked = songs.parsedNotes(linkInOrder: true)
        #expect(linked.links.map { [$0.from, $0.to] } == [["r0", "r1"], ["r1", "r2"]])
        #expect(linked.links.allSatisfy { $0.tentative })
        #expect(linked.links[0].notes == [.text("124 BPM, 8A")])
        // The text, read back by Paste Notes as typed, is the same songs.
        #expect(NotesParser.parse(songs.text).refs.count >= 2)
    }

    @Test("Furniture: times, dates, counts and buttons aren't songs; a title that's a number or a word like one is")
    func furniture() {
        for text in ["9:41", "9:41 Tue 1 Dec", "3:41", "24 songs, 1 hour 32 minutes", "1 hr 12 min", "1h 12m", "Updated Tuesday",
                     "1 December 2026 at 21:04", "2026-11-02", "Dec 1, 2026"] {
            #expect(ScreenshotText.kind(of: text) == .chrome || ScreenshotText.kind(of: text) == .duration, "\(text)")
        }
        for text in ["24 Hours", "4 AM in Kraków", "Lantern Road", "Seven Seconds", "1999"] {
            #expect(ScreenshotText.kind(of: text) != .chrome, "\(text)")
        }
        #expect(ScreenshotText.kind(of: "124.00") == .bpm)
        #expect(ScreenshotText.kind(of: "8A") == .key)
        #expect(ScreenshotText.kind(of: "F#m") == .key)
        #expect(ScreenshotText.clean("Glasshouse Summer (Extended Mix) ...") == "Glasshouse Summer (Extended Mix)")
        #expect(ScreenshotText.clean("• Late Night Set") == "Late Night Set")
        #expect(ScreenshotText.clean("ВРМ") == "BPM")
        #expect(ScreenshotText.clean("ЗА") == "3A")
        #expect(ScreenshotText.clean("Москва") == "Москва")
        #expect(ScreenshotText.clean("Orbit Bloom (teat. Kaito Ren)") == "Orbit Bloom (feat. Kaito Ren)")
        var cut = "The Longest Night of the Year Kee..."
        #expect(ScreenshotText.removeTruncation(&cut))
        #expect(cut == "The Longest Night of the Year Kee")
    }

    @Test("A tracklist with times: \"00:00 Artist - Title\" lines are songs, the times go")
    func timestamps() {
        let lines = ["Lumen Hall, 28 Nov", "00:00 Mira Vale - Lantern Road", "04:12 Odd Harbour - Night Bus Home",
                     "09:30 Kasia Wrona - Spätkauf at Six", "[1:02:33] Lumen Hall - Copper Skyline"]
        let texts = lines.enumerated().map { index, text in
            ScreenText(
                text: text, confidence: 1,
                frame: CGRect(x: 60, y: 300 + CGFloat(index) * 66, width: 800, height: index == 0 ? 90 : 48), contrast: 1
            )
        }
        let rows = ScreenshotRows.rows(in: ScreenTextPage(size: CGSize(width: 1179, height: 2556), texts: texts))
        #expect(rows.map { PasteLine.song(title: $0.title, artist: $0.artist) } == [
            "Mira Vale - Lantern Road", "Odd Harbour - Night Bus Home", "Kasia Wrona - Spätkauf at Six", "Lumen Hall - Copper Skyline",
        ])
        #expect(ScreenshotText.kind(of: "9:41 Tue 1 Dec") == .chrome)
    }

    @Test("The confidence rule")
    func confidence() {
        #expect(row("Lantern Road", "Mira Vale").confidence == 1)
        #expect(row("Lantern Road", nil).confidence == 0.8)
        #expect(!ScreenshotSong(title: "Lantern Road", artist: nil, confidence: 0.8, screenshot: 0, mayBeReversed: false).isDoubtful)
        #expect(ScreenshotRow(title: "Lantern Ro", artist: nil, isTruncated: true).confidence < ScreenshotRows.doubtfulBelow)
        #expect(row("Lantern Road", "Mira Vale", confidence: 0.5).confidence < ScreenshotRows.doubtfulBelow)
    }
}
