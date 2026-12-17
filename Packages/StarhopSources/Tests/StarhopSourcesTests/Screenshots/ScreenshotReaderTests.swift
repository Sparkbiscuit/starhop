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

    @Test("The mixes fixture reaches Transitions even with Link Them in Order off")
    func readsExplicitLinks() async throws {
        let fixture = try #require(try Self.fixtures().first { $0.name == "notes-iphone-mixes" })
        let (_, songs) = try await Self.score(fixture)
        #expect(songs.songs.map(\.line) == fixture.rows.map(\.line))
        let parsed = songs.parsedNotes(linkInOrder: false)
        #expect(parsed.links.count == fixture.rows.count)
        #expect(parsed.links.allSatisfy { $0.kind == .transition })
    }

    @Test("The numbered tracklist fixture keeps each title and artist separate")
    func readsTracklistArtists() async throws {
        let fixture = try #require(try Self.fixtures().first { $0.name == "tracklist-title-over-artist" })
        let (_, songs) = try await Self.score(fixture)
        #expect(songs.songs.map(\.line) == fixture.rows.map(\.line))
        #expect(songs.parsedNotes(linkInOrder: false).links.isEmpty)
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

    /// The join is what's checked here, so accents are folded: since macOS 27.3, Vision reads this dark
    /// screenshot's 13 pt grey "Žana Kovač" as "Zana" (with the same confidence, and no other candidate), on a
    /// row only the second screenshot shows. The score test above still counts that row as near, not exact.
    @Test("Two screenshots of one list read each row once, the cut-off row in full")
    func overlap() async throws {
        let fixture = try #require(try Self.fixtures().first { $0.images.count > 1 && !$0.rows.isEmpty })
        let (_, songs) = try await Self.score(fixture)
        func unaccented(_ line: String) -> String { line.folding(options: .diacriticInsensitive, locale: nil) }
        #expect(songs.songs.map { unaccented($0.line) } == fixture.rows.map { unaccented($0.line) })
        #expect(songs.rowsPerScreenshot.count == 2)
    }

    @Test("A settings page and a chat read as nothing, each screenshot at 0 rows (the empty state)")
    func notSongs() async throws {
        let fixtures = try Self.fixtures().filter(\.rows.isEmpty)
        #expect(fixtures.map(\.name) == ["settings-iphone", "chat-iphone"])
        for fixture in fixtures {
            let songs = try await ScreenshotReader().read(fixture.images.map(Self.image))
            #expect(songs.songs.isEmpty, "\(fixture.name) read \(songs.songs.map(\.line))")
            #expect(songs.rowsPerScreenshot == fixture.images.map { _ in 0 }, "\(fixture.name)")
        }
    }

    /// The reading page marks a screenshot that read no rows ("No songs found in this screenshot") and
    /// carries on with the others: `PasteNotesModel` sets each one's state from the rows it gave.
    @Test("Mixed with a playlist, the About page gives 0 rows and the playlist its songs")
    func mixed() async throws {
        let list = try #require(try Self.fixtures().first { $0.name == "apple-music-iphone-light" })
        let images = try ["apple-music-iphone-light.png", "settings-iphone-dark.png", "chat-iphone-light.png"].map(Self.image)
        let songs = try await ScreenshotReader().read(images)
        #expect(songs.rowsPerScreenshot == [list.rows.count, 0, 0])
        #expect(songs.songs.map(\.line) == list.rows.map(\.line))
        #expect(Set(songs.songs.map(\.screenshot)) == [0])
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

    /// A phone page of lines from the top, each line's cells at their x (points at 3x), 16 pt apart, with the
    /// contrast each line is drawn in.
    func page(_ lines: [(cells: [(String, CGFloat)], contrast: Double)], height: CGFloat = 48, step: CGFloat = 66) -> ScreenTextPage {
        var texts: [ScreenText] = []
        for (index, line) in lines.enumerated() {
            for (text, x) in line.cells {
                texts.append(ScreenText(
                    text: text, confidence: 1,
                    frame: CGRect(x: x, y: 300 + CGFloat(index) * step, width: CGFloat(text.count) * 22, height: height),
                    contrast: line.contrast
                ))
            }
        }
        return ScreenTextPage(size: CGSize(width: 1179, height: 2556), texts: texts)
    }

    func lines(_ page: ScreenTextPage) -> [String] {
        ScreenshotSongs(pages: [ScreenshotRows.rows(in: page)]).songs.map(\.line)
    }

    @Test("Numbered mix notes keep the entire link line, even if OCR separates the number or arrow")
    func numberedMixes() {
        let screenshot = page([
            ([("Mixes that worked", 60)], 1),
            ([("Friday warm-up", 60)], 0.6),
            ([("1.", 60), ("Overpass > Firelight", 145)], 1),
            ([("2) Night Ferry -> Sundial (long blend)🔥", 60)], 1),
            ([("03 Weekender → Satellite Hearts?", 60)], 1),
            ([("4.", 60), ("Copper Sun", 145), (">", 375), ("Morning Platform", 408)], 1),
            ([("5. Low Orbit x Last Tram Home", 60)], 1),
            ([("6. Kiosk Lights > Neon Fjord mashup", 60)], 1),
        ])
        // " x " with no dash is Paste Notes' mashup, so line 5 stays one; an arrow into a song marked "mashup" is
        // still an arrow.
        let expected = [
            "Overpass > Firelight", "Night Ferry -> Sundial (long blend)🔥",
            "Weekender → Satellite Hearts?", "Copper Sun > Morning Platform", "Low Orbit x Last Tram Home",
            "Kiosk Lights > Neon Fjord mashup",
        ]
        let songs = ScreenshotSongs(pages: [ScreenshotRows.rows(in: screenshot)])
        #expect(songs.text == expected.joined(separator: "\n"))
        let parsed = songs.parsedNotes(linkInOrder: false)
        #expect(parsed.links.map { link in [parsed.ref(link.from)?.raw, parsed.ref(link.to)?.raw] } == [
            ["Overpass", "Firelight"], ["Night Ferry", "Sundial"], ["Weekender", "Satellite Hearts"],
            ["Copper Sun", "Morning Platform"], ["Low Orbit", "Last Tram Home"], ["Kiosk Lights", "Neon Fjord"],
        ])
        #expect(parsed.links.map(\.kind) == [.transition, .transition, .transition, .transition, .mashup, .mashup])
        #expect(parsed.links[1].notes == [.text("long blend")])
        #expect(parsed.links[1].rating == 1)
        #expect(parsed.links[2].tentative)
        let linked = songs.parsedNotes(linkInOrder: true)
        #expect(Array(linked.links.prefix(parsed.links.count)) == parsed.links)
        #expect(linked.links.count == parsed.refs.count - 1)
    }

    @Test("Collaborations in a dashed list are one song by both artists, never a mashup; an arrow is still a link")
    func collaborations() {
        let screenshot = page([
            "Mira Vale x Odd Harbour - Lantern Road", "Lumen Hall vs Static Orchard - Copper Skyline",
            "Noor + Ellis - Undertow", "Kasia Wrona - Spätkauf at Six", "Overpass > Firelight",
        ].map { ([($0, 60)], 1) })
        let songs = ScreenshotSongs(pages: [ScreenshotRows.rows(in: screenshot)])
        #expect(songs.songs.map(\.line) == [
            "Mira Vale & Odd Harbour - Lantern Road", "Lumen Hall & Static Orchard - Copper Skyline",
            "Noor & Ellis - Undertow", "Kasia Wrona - Spätkauf at Six", "Overpass > Firelight",
        ])
        let parsed = songs.parsedNotes(linkInOrder: false)
        #expect(parsed.refs.map(\.raw) == [
            "Mira Vale & Odd Harbour - Lantern Road", "Lumen Hall & Static Orchard - Copper Skyline",
            "Noor & Ellis - Undertow", "Kasia Wrona - Spätkauf at Six", "Overpass", "Firelight",
        ])
        #expect(parsed.links.map(\.kind) == [.transition])
    }

    @Test("A line goes to Paste Notes whole for an arrow, or a mashup with no dash; with a dash it's a collaboration")
    func noteLinks() {
        let kept = [
            ("1. Overpass > Firelight", "Overpass > Firelight"), ("Night Ferry -> Sundial (long blend)", "Night Ferry -> Sundial (long blend)"),
            ("Weekender → Satellite Hearts?", "Weekender → Satellite Hearts?"), ("Copper Sun » Morning Platform", "Copper Sun » Morning Platform"),
            ("Kiosk Lights > Neon Fjord mashup", "Kiosk Lights > Neon Fjord mashup"), ("Lantern Road (> Night Bus Home?)", "Lantern Road (> Night Bus Home?)"),
            ("5. Low Orbit x Last Tram Home", "Low Orbit x Last Tram Home"), ("Night Ferry vs Glasshouse", "Night Ferry vs Glasshouse"),
            // Kept whole too, but as a mashup with no number or length on its line it isn't a song (`aloneIsNotASong`).
            ("Help / Support", "Help / Support"),
        ]
        for (raw, line) in kept {
            #expect(ScreenshotText.noteLink(raw) == line, "\(raw)")
        }
        #expect(ScreenshotText.isTransition("Kiosk Lights > Neon Fjord mashup"))
        #expect(!ScreenshotText.isTransition("Night Ferry vs Glasshouse"))
        for text in [
            "Mira Vale x Odd Harbour - Lantern Road", "2. Lumen Hall vs Static Orchard - Copper Skyline", "Noor + Ellis - Undertow",
            "Armin van Buuren vs Vini Vici - Great Spirit", "Back in Black - AC/DC", "Lantern Road mashup", "Lantern Road",
        ] {
            #expect(ScreenshotText.noteLink(text) == nil, "\(text)")
        }
    }

    @Test("\" vs \" with no dash stays Paste Notes' mashup; with a dash it's one song by both artists")
    func mashupOrCollaboration() {
        let songs = ScreenshotSongs(pages: [ScreenshotRows.rows(in: page([
            ([("1. Night Ferry vs Glasshouse", 60)], 1),
            ([("2. Armin van Buuren vs Vini Vici - Great Spirit", 60)], 1),
        ]))])
        #expect(songs.songs.map(\.line) == ["Night Ferry vs Glasshouse", "Armin van Buuren & Vini Vici - Great Spirit"])
        let parsed = songs.parsedNotes(linkInOrder: false)
        #expect(parsed.refs.map(\.raw) == ["Night Ferry", "Glasshouse", "Armin van Buuren & Vini Vici - Great Spirit"])
        #expect(parsed.links.map(\.kind) == [.mashup])
    }

    @Test("A complete link is its own signal on a short page, while plain words still need one")
    func shortMixNotes() {
        #expect(lines(page([([("1. Overpass > Firelight", 60)], 1), ([("2) Night Ferry > Sundial", 60)], 1)])) == [
            "Overpass > Firelight", "Night Ferry > Sundial",
        ])
        #expect(lines(page([([("Something to try", 60)], 1), ([("Firelight » Night Ferry", 60)], 1)])) == [
            "Firelight » Night Ferry",
        ])
    }

    @Test("Numbered tracks with a duration keep the artist below the title as its own field")
    func numberedTitleOverArtist() {
        let tracks: [(cells: [(String, CGFloat)], contrast: Double)] = [
            ([("1", 60), ("Kalimba Rain", 130), ("3:41", 940)], 1),
            ([("Tunde Akin", 130)], 0.6),
            ([("2. Night Bus Home", 60), ("5:48", 940)], 1),
            ([("Odd Harbour x Mira Vale", 130)], 0.6),
            ([("03 Copper Skyline", 60), ("4:05", 940)], 1),
            ([("2 Many DJs", 130)], 0.6),
        ]
        let rows = ScreenshotRows.rows(in: page(tracks, step: 56))
        let songs = ScreenshotSongs(pages: [rows])
        let expected = [
            "Kalimba Rain - Tunde Akin", "Night Bus Home - Odd Harbour & Mira Vale", "Copper Skyline - 2 Many DJs",
        ]
        #expect(songs.songs.map(\.line) == expected)
        #expect(songs.text == expected.joined(separator: "\n"))
        #expect(songs.parsedNotes(linkInOrder: false).refs.map(\.raw) == expected)
        #expect(songs.parsedNotes(linkInOrder: false).links.isEmpty)
        #expect(rows.allSatisfy { !$0.mayBeReversed })
        #expect(lines(page(Array(tracks.prefix(2)), step: 56)) == ["Kalimba Rain - Tunde Akin"])
    }

    @Test("A row's length grouped onto its artist's line leaves the artist with its title, number read or missed")
    func lengthOnTheArtistLine() {
        let tracks: [(cells: [(String, CGFloat)], contrast: Double)] = [
            ([("1", 60), ("Kalimba Rain", 130), ("3:41", 940)], 1),
            ([("Tunde Akin", 130)], 0.6),
            // The number read, the length grouped with the artist.
            ([("2", 60), ("Night Bus Home", 130)], 1),
            ([("Odd Harbour", 130), ("5:48", 940)], 0.6),
            // No number read, the length on the title's line: the missed-number rule.
            ([("Copper Skyline", 130), ("4:05", 940)], 1),
            ([("Lumen Hall", 130)], 0.6),
            // No number read and the length grouped with the artist.
            ([("Neon Fjord", 130)], 1),
            ([("Pelle Kvist", 130), ("5:59", 940)], 0.6),
            // No number read before a title that starts with one.
            ([("7 Rings", 130), ("2:58", 940)], 1),
            ([("Tide Index", 130)], 0.6),
            ([("6", 60), ("Saltwater Radio", 130), ("4:31", 940)], 1),
            ([("Ama Quaye", 130)], 0.6),
        ]
        #expect(lines(page(tracks, step: 56)) == [
            "Kalimba Rain - Tunde Akin", "Night Bus Home - Odd Harbour", "Copper Skyline - Lumen Hall",
            "Neon Fjord - Pelle Kvist", "7 Rings - Tide Index", "Saltwater Radio - Ama Quaye",
        ])
        // A numbered list whose numbers Vision read with their titles keeps them: "12 Lantern Road" is row 12.
        let merged: [(cells: [(String, CGFloat)], contrast: Double)] = [
            ([("11 Kalimba Rain", 60), ("3:41", 940)], 1), ([("Tunde Akin", 130)], 0.6),
            ([("12 Lantern Road", 60), ("6:12", 940)], 1), ([("Mira Vale", 130)], 0.6),
            ([("13", 60), ("Night Bus Home", 130), ("5:48", 940)], 1), ([("Odd Harbour", 130)], 0.6),
        ]
        #expect(lines(page(merged, step: 56)) == [
            "Kalimba Rain - Tunde Akin", "Lantern Road - Mira Vale", "Night Bus Home - Odd Harbour",
        ])
    }

    @Test("Vision's boxes: a length a little under the row's middle joins the artist's line, and still reads with its row")
    func lengthGroupedWithTheArtist() {
        // Points at 3x: 16 pt boxes, the artist 56 px under its title, rows 150 px apart. Each row's length sits
        // 6 px under the row's middle, 34 px from the title's middle and 22 from the artist's.
        func text(_ text: String, _ x: CGFloat, _ y: CGFloat, contrast: Double = 1) -> ScreenText {
            ScreenText(text: text, confidence: 1, frame: CGRect(x: x, y: y, width: CGFloat(text.count) * 22, height: 48), contrast: contrast)
        }
        let texts = [
            text("1", 60, 300), text("Kalimba Rain", 130, 300), text("3:41", 940, 300), text("Tunde Akin", 130, 356, contrast: 0.6),
            text("2", 60, 450), text("Night Bus Home", 130, 450), text("5:48", 940, 484), text("Odd Harbour", 130, 506, contrast: 0.6),
            text("Copper Skyline", 130, 600), text("4:05", 940, 634), text("Lumen Hall", 130, 656, contrast: 0.6),
            text("4", 60, 750), text("Neon Fjord", 130, 750), text("5:59", 940, 750), text("Pelle Kvist", 130, 806, contrast: 0.6),
        ]
        let grouped = Line.group(texts.compactMap { Cell($0) }).map { $0.cells.map(\.text) }
        #expect(grouped.contains(["Odd Harbour", "5:48"]))
        #expect(grouped.contains(["Lumen Hall", "4:05"]))
        let page = ScreenTextPage(size: CGSize(width: 1179, height: 2556), texts: texts)
        #expect(lines(page) == [
            "Kalimba Rain - Tunde Akin", "Night Bus Home - Odd Harbour", "Copper Skyline - Lumen Hall", "Neon Fjord - Pelle Kvist",
        ])
    }

    @Test("A line with no artist is a song only when its row shows a track: a number, a length, a key or BPM")
    func aloneIsNotASong() {
        let menu = ["Give a Friend Two Weeks of Pro", "Support", "Privacy Policy", "Terms of Use", "Restore Purchases", "Redeem Code"]
        #expect(lines(page(menu.map { ([($0, 60)], 1) })).isEmpty)
        let chat = ["hey are you still playing Lumen", "yes, doors at 10 and I'm on at midnight", "Hey, Theo", "see you there"]
        #expect(lines(page(chat.map { ([($0, 60)], 1) })).isEmpty)
        // A menu's " / ", " + " and " vs " read as a mashup, but with no number or length on the line (as a title
        // alone needs) they're words.
        let pairedMenu = ["Account", "Help / Support", "Terms / Privacy", "Import + Export", "Light vs Dark"]
        #expect(lines(page(pairedMenu.map { ([($0, 60)], 1) })).isEmpty)

        let titles = ["Lantern Road", "Night Bus Home", "Copper Skyline", "Neon Fjord"]
        // A length after each.
        #expect(lines(page(titles.map { ([($0, 60), ("5:48", 1000)], 1) })) == titles)
        // A key and BPM on each row.
        #expect(lines(page(titles.map { ([($0, 60), ("124", 900), ("8A", 1000)], 1) })) == titles)
        // A list number before each, one line a song.
        #expect(lines(page(titles.enumerated().map { ([("\($0 + 1). \($1)", 60)], 1) })) == titles)
        // A length before the title isn't one (a time stamp), nor a number after it (a glyph read as "7").
        #expect(lines(page(titles.map { ([("5:48", 20), ($0, 160), ("7", 1000)], 1) })).isEmpty)
        // "Title, Artist" on one line has its artist.
        let commaLines = ["Lantern Road, Mira Vale", "Night Bus Home, Odd Harbour", "Café de Flore, Tomás Écija"]
        #expect(lines(page(commaLines.map { ([($0, 60)], 1) })) == commaLines)
    }

    @Test("A settings group's footer under its last row isn't that row's artist")
    func footerIsNotAnArtist() {
        // A header, three rows and a footer close under the last, the header and footer dimmer.
        let rows = ScreenshotRows.rows(in: page([
            ([("PURCHASES", 60)], 0.5), ([("Restore Purchases", 60)], 1), ([("Redeem Code", 60)], 1),
            ([("Manage Subscriptions", 60)], 1), ([("Nothing to restore on this Apple Account.", 60)], 0.5),
        ], step: 56))
        #expect(rows.isEmpty, "\(rows.map(\.title))")
        // The same rhythm with artists under titles is a list.
        let list = ScreenshotRows.rows(in: page([
            ([("Lantern Road", 60)], 1), ([("Mira Vale", 60)], 0.5), ([("Night Bus Home", 60)], 1), ([("Odd Harbour", 60)], 0.5),
        ], step: 56))
        #expect(list.map { PasteLine.song(title: $0.title, artist: $0.artist) } == ["Lantern Road - Mira Vale", "Night Bus Home - Odd Harbour"])
    }

    /// One box as Vision gave it, in pixels: top, bottom, left, right.
    func box(_ text: String, _ top: CGFloat, _ bottom: CGFloat, _ left: CGFloat, _ right: CGFloat, contrast: Double) -> ScreenText {
        ScreenText(text: text, confidence: 1, frame: CGRect(x: left, y: top, width: right - left, height: bottom - top), contrast: contrast)
    }

    @Test("A chat's wrapped lines, all one ink, read as nothing however much Vision's boxes vary in height")
    func oneInkIsNoArtist() {
        // The grey bubbles of chat-iphone-dark as Vision read them on macOS 27.3: one 17 pt font, boxes 46 to 63 px
        // tall. Split by height, the short ones paired as artists under the line before ("on Saturday?").
        let texts = [
            box("hey are you still playing Lumen", 546.0, 602.0, 89.0, 793.4, contrast: 0.87),
            box("on Saturday?", 612.2, 665.8, 88.8, 393.1, contrast: 0.87),
            box("amazing. play that one from", 954.8, 1011.0, 89.0, 726.7, contrast: 0.87),
            box("last time", 1024.6, 1070.7, 85.1, 289.4, contrast: 0.87),
            box("the one with the piano at the", 1136.8, 1193.0, 85.3, 745.2, contrast: 0.87),
            box("end, everyone lost it", 1207.0, 1267.0, 89.0, 552.4, contrast: 0.87),
            box("can I bring Ana and her", 1638.0, 1694.1, 89.0, 622.9, contrast: 0.87),
            box("flatmates?", 1700.7, 1750.7, 85.1, 333.8, contrast: 0.87),
            box("you're the best", 1970.1, 2032.9, 84.2, 442.0, contrast: 0.87),
        ]
        let rows = ScreenshotRows.rows(in: ScreenTextPage(size: CGSize(width: 1179, height: 2556), texts: texts))
        #expect(rows.isEmpty, "\(rows.map { "\($0.title) | \($0.artist ?? "")" })")
    }

    @Test("A table row beside a taller sidebar item keeps its cells on its own line")
    func sidebarBesideARow() {
        // apple-music-ipad-light as Vision read it on macOS 27.3. "Recently Added" sits 20 px above its row's middle,
        // inside half its height, so top to bottom it took the row's artist and length, and the row lost them.
        let sidebar = 0.93, title = 1.0, other = 0.47
        let texts = [
            box("• Recently Added", 522.3, 580.4, 41.4, 336.9, contrast: sidebar),
            box("5:26", 547.9, 589.5, 2231.8, 2304.7, contrast: other),
            box("Echo Ferry", 550.9, 591.5, 1318.5, 1475.5, contrast: other),
            box("Low Tide", 554.7, 589.7, 1756.2, 1888.2, contrast: other),
            box("Low Tide Disco", 553.4, 594.4, 752.9, 968.6, contrast: title),
            box("• Artists", 597.8, 657.5, 41.0, 208.9, contrast: sidebar),
            box("3:33", 641.5, 679.7, 2231.8, 2308.2, contrast: other),
            box("Mañana", 645.0, 679.7, 1756.3, 1870.8, contrast: other),
            box("Rafe Collis", 640.6, 684.1, 1318.7, 1471.9, contrast: other),
            box("Mañana Club", 645.0, 680.0, 753.2, 975.3, contrast: title),
            box("• Albums", 676.0, 732.0, 41.7, 222.1, contrast: sidebar),
            box("6:47", 735.2, 773.3, 2231.8, 2308.2, contrast: other),
            box("Nachtfahrt", 735.0, 773.5, 1756.2, 1916.0, contrast: other),
            box("Ilse Vermeer", 733.3, 775.2, 1315.1, 1499.8, contrast: other),
            box("Straße der Nacht", 734.7, 774.1, 752.8, 996.6, contrast: title),
            box("• Songs", 749.0, 808.0, 41.7, 204.8, contrast: sidebar),
            box("Mae Cordell", 825.0, 863.5, 1319.0, 1492.5, contrast: other),
            box("Orbit Bloom (feat. Kaito Ren)", 825.0, 867.0, 753.2, 1155.8, contrast: title),
            box("Orbit", 825.3, 866.9, 1752.8, 1839.6, contrast: other),
            box("4:24", 824.9, 867.4, 2228.1, 2308.4, contrast: other),
        ]
        let grouped = Line.group(texts.compactMap { Cell($0) }).map { $0.cells.map(\.text) }
        #expect(grouped.contains(["Recently Added"]))
        #expect(grouped.contains(["Low Tide Disco", "Echo Ferry", "Low Tide", "5:26"]))
        let page = ScreenTextPage(size: CGSize(width: 2388, height: 1668), texts: texts)
        #expect(lines(page) == [
            "Low Tide Disco - Echo Ferry", "Mañana Club - Rafe Collis", "Straße der Nacht - Ilse Vermeer",
            "Orbit Bloom (feat. Kaito Ren) - Mae Cordell",
        ])
    }

    @Test("\"Title, Artist\" and sentences")
    func commaAndSentences() {
        for text in ["Lantern Road, Mira Vale", "Night of the Year, Velia Marchetti", "Paper Moons (feat. Ines Okafor), Jules Ferrant", "4 AM in Kraków, Matteo Brivio"] {
            #expect(ScreenshotText.isTitleCommaArtist(text), "\(text)")
        }
        for text in ["Hey, Theo", "yes, doors at 10", "Free plan, 12 of 20 transitions.", "Sure, I'll put you all on the list",
                     "Lantern Road, Mira Vale, Odd Harbour", "Lantern Road", "Happy Birthday, Theo!"] {
            #expect(!ScreenshotText.isTitleCommaArtist(text), "\(text)")
        }
        #expect(ScreenshotText.isSentence("Nothing to restore on this Apple Account."))
        #expect(ScreenshotText.isSentence("Couldn't reach the App Store. Try again in a moment."))
        for text in ["Mira Vale", "Sammy Davis Jr.", "Noor & Ellis", "Velia Marchetti & Kestrel Moss"] {
            #expect(!ScreenshotText.isSentence(text), "\(text)")
        }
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
