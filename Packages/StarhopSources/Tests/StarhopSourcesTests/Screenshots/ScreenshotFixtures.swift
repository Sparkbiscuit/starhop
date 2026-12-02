#if canImport(AppKit)
import AppKit
import CoreGraphics
import Foundation

/// Synthetic screenshots of playlists and tracklists for `ScreenshotReader`'s tests: the layouts DJs
/// screenshot (Apple Music on iPhone and iPad, a Spotify-style playlist, rekordbox-style and djay-style
/// tables, numbered lists in Notes), light and dark, drawn with SF Pro at device resolution. Every title and
/// artist is made up. The hard cases are in on purpose: titles cut with "…", "(feat. …)", remixes in
/// parentheses, explicit "E" badges and a title that really ends in a letter ("Plan B"), covers (two with a
/// word on them), a row half under the mini player, an artist line peeking out under the bar, a now-playing
/// bar, a "Recommended" section, wrapped lines, a section header in a tracklist, and two screenshots of one
/// list that overlap by three rows. Two screens that aren't songs at all, a settings page (Starhop's own
/// About) and a chat, each in light and dark, must read as nothing.
///
/// `ScreenshotFixtures.make()` draws them all and says what each should read as. The PNGs and
/// `expected.json` in Fixtures/ are its output, written by `ScreenshotFixtureWriter` when
/// `STARHOP_WRITE_SCREENSHOT_FIXTURES=1`; the tests read the committed files, so a change in how macOS draws
/// text can't move them.
enum ScreenshotFixtures {
    /// One song as an app would show it.
    struct Song {
        var title: String
        var artist: String
        var explicit = false
        var album = ""
        var bpm = ""
        var key = ""
        var time = "3:41"
    }

    /// A row the reader should find: the line Paste Notes should get, and the BPM and key when the screen shows them.
    struct Row: Codable, Hashable {
        var line: String
        var bpm: String?
        var key: String?
    }

    /// One fixture: one screenshot, or several of one list in scroll order.
    struct Fixture: Codable {
        var name: String
        var layout: String
        var device: String
        var appearance: String
        var images: [String]
        var rows: [Row]
    }

    struct Drawn {
        var fixture: Fixture
        var images: [FixtureCanvas]
        /// What each image's file name ends in, when it isn't its number ("-light", "-dark").
        var imageSuffixes: [String]?
    }

    static func make() -> [Drawn] {
        [
            appleMusicPhoneTop(),
            appleMusicPhoneScrolled(),
            spotifyPhoneTop(),
            spotifyPhoneEnd(),
            rekordboxPad(),
            djayPad(),
            appleMusicPad(),
            notesNumbered(),
            notesTracklist(),
            settingsPhone(),
            chatPhone(),
        ]
    }

    // MARK: - The songs

    /// Made-up songs, in the order the lists use them.
    static let songs: [Song] = [
        Song(title: "Lantern Road", artist: "Mira Vale", album: "Lantern Road", bpm: "124.00", key: "8A", time: "6:12"),
        Song(title: "Night Bus Home", artist: "Odd Harbour", album: "Late Lines", bpm: "122.00", key: "5A", time: "5:48"),
        Song(title: "Copper Skyline", artist: "Lumen Hall", explicit: true, album: "Copper", bpm: "126.00", key: "9B", time: "4:05"),
        Song(title: "Spätkauf at Six", artist: "Kasia Wrona", album: "Kiezgeschichten", bpm: "123.00", key: "10A", time: "6:30"),
        Song(title: "Łaszewo Morning", artist: "Zofia Brzęk", album: "Łaszewo", bpm: "118.00", key: "4A", time: "7:02"),
        Song(title: "Paper Moons (feat. Ines Okafor)", artist: "Jules Ferrant", album: "Paper Moons", bpm: "125.00", key: "11B", time: "3:58"),
        Song(title: "Undertow (Odd Harbour Remix)", artist: "Noor & Ellis", album: "Undertow Remixes", bpm: "124.00", key: "6A", time: "6:44"),
        Song(title: "Café Sólo", artist: "Tomás Écija", album: "Sobremesa", bpm: "120.00", key: "2B", time: "5:15"),
        Song(title: "Velvet Static", artist: "Cass Ondine", explicit: true, album: "Static Bloom", bpm: "127.00", key: "7A", time: "3:22"),
        Song(title: "The Longest Night of the Year Keeps Calling Me Back Home Again", artist: "Velia Marchetti", album: "Longest Night", bpm: "121.00", key: "3A", time: "8:10"),
        Song(title: "Neon Fjord", artist: "Pelle Kvist", album: "Nordlys", bpm: "128.00", key: "12A", time: "5:59"),
        Song(title: "Kiosk Lights (Night Bus Edit)", artist: "Saskia Brandt", album: "Kiosk", bpm: "124.00", key: "8B", time: "4:47"),
        Song(title: "Après Minuit", artist: "Léon Moreau", album: "Après", bpm: "119.00", key: "1A", time: "6:03"),
        Song(title: "Ölfeld", artist: "Björn Ahlqvist", album: "Ölfeld EP", bpm: "130.00", key: "9A", time: "6:21"),
        Song(title: "Señales", artist: "Duo Sombra", explicit: true, album: "Señales", bpm: "122.00", key: "4B", time: "3:49"),
        Song(title: "Saltwater Radio", artist: "Ama Quaye", album: "Saltwater", bpm: "117.00", key: "6B", time: "4:31"),
        Song(title: "Brutalist Garden", artist: "Static Orchard", album: "Concrete", bpm: "126.00", key: "11A", time: "7:15"),
        Song(title: "Midnight Tram", artist: "Oskar Wendt", album: "Tram", bpm: "123.00", key: "5B", time: "5:37"),
        Song(title: "Glasshouse Summer (Extended Mix)", artist: "Linnea Falk", album: "Glasshouse", bpm: "124.00", key: "10B", time: "6:58"),
        Song(title: "Cœur Électrique", artist: "Aurélie Fontaine", album: "Électrique", bpm: "125.00", key: "2A", time: "4:12"),
        Song(title: "Low Tide Disco", artist: "Echo Ferry", album: "Low Tide", bpm: "121.00", key: "7B", time: "5:26"),
        Song(title: "Mañana Club", artist: "Rafe Collis", explicit: true, album: "Mañana", bpm: "126.00", key: "3B", time: "3:33"),
        Song(title: "Straße der Nacht", artist: "Ilse Vermeer", album: "Nachtfahrt", bpm: "129.00", key: "12B", time: "6:47"),
        Song(title: "Orbit Bloom (feat. Kaito Ren)", artist: "Mae Cordell", album: "Orbit", bpm: "122.00", key: "1B", time: "4:24"),
        Song(title: "Plan B", artist: "Ferro Twins", album: "Plan B", bpm: "127.00", key: "8A", time: "3:51"),
        Song(title: "Marble Hallways", artist: "Søren Lund", album: "Hallways", bpm: "120.00", key: "4A", time: "5:08"),
        Song(title: "Fête Foraine (Lumen Hall Remix)", artist: "Žana Kovač", album: "Fête", bpm: "124.00", key: "9B", time: "6:36"),
        Song(title: "Small Hours", artist: "Hollow Pines", album: "Small Hours", bpm: "118.00", key: "6A", time: "4:58"),
        Song(title: "Tangerine Haze", artist: "Glass Arcade", album: "Haze", bpm: "123.00", key: "10A", time: "5:44"),
        Song(title: "Satellite Hearts", artist: "Ruby Okoro", explicit: true, album: "Satellite", bpm: "125.00", key: "11B", time: "3:40"),
        Song(title: "Riverbank Strobe", artist: "Tide Index", album: "Strobe", bpm: "128.00", key: "7A", time: "6:15"),
        Song(title: "4 AM in Kraków", artist: "Matteo Brivio", album: "Kraków", bpm: "122.00", key: "2B", time: "5:52"),
    ]

    static func song(_ index: Int) -> Song { songs[index % songs.count] }

    static func line(_ title: String, _ artist: String?) -> String {
        guard let artist, !artist.isEmpty else { return title }
        return "\(title) - \(artist)"
    }

    // MARK: - Themes

    struct Theme {
        var background: CGColor
        var label: CGColor
        var secondary: CGColor
        var fill: CGColor
        var hairline: CGColor
        var dark: Bool

        static let light = Theme(
            background: .rgb(0xFF_FF_FF), label: .rgb(0x00_00_00), secondary: .rgb(0x8A_8A_8E),
            fill: .rgb(0xF2_F2_F7), hairline: .rgb(0xD1_D1_D6), dark: false
        )
        static let dark = Theme(
            background: .rgb(0x00_00_00), label: .rgb(0xFF_FF_FF), secondary: .rgb(0x8D_8D_93),
            fill: .rgb(0x1C_1C_1E), hairline: .rgb(0x38_38_3A), dark: true
        )
        var appearance: String { dark ? "dark" : "light" }
    }

    static let musicRed = CGColor.rgb(0xFA_24_3C)

    // MARK: - Phone chrome

    static func phone(_ theme: Theme) -> FixtureCanvas {
        FixtureCanvas(pixelWidth: 1179, pixelHeight: 2556, scale: 3, background: theme.background)
    }

    static func statusBar(_ c: FixtureCanvas, _ color: CGColor) {
        c.text("9:41", x: 58, top: 17, size: 17, weight: .semibold, color: color, align: .center)
        // Signal, Wi-Fi and battery as shapes: no words.
        for i in 0..<4 {
            let h = CGFloat(4 + i * 2)
            c.fill(CGRect(x: 292 + CGFloat(i) * 5, y: 30 - h, width: 3, height: h), color, radius: 1)
        }
        c.circle(center: CGPoint(x: 322, y: 26), radius: 4, color)
        c.fill(CGRect(x: 336, y: 19, width: 26, height: 12), color, radius: 3.5)
    }

    static func chevron(_ c: FixtureCanvas, x: CGFloat, y: CGFloat, _ color: CGColor) {
        c.stroke(from: CGPoint(x: x + 6, y: y - 8), to: CGPoint(x: x, y: y), color, width: 2.5)
        c.stroke(from: CGPoint(x: x, y: y), to: CGPoint(x: x + 6, y: y + 8), color, width: 2.5)
    }

    static func moreDots(_ c: FixtureCanvas, centerX: CGFloat, y: CGFloat, _ color: CGColor) {
        for i in -1...1 {
            c.circle(center: CGPoint(x: centerX + CGFloat(i) * 6, y: y), radius: 1.8, color)
        }
    }

    static func glassButton(_ c: FixtureCanvas, center: CGPoint, theme: Theme) {
        c.circle(center: center, radius: 22, theme.dark ? .rgb(0x2C_2C_2E) : .rgb(0xEF_EF_F4))
    }

    /// Apple Music's floating tab bar: four tabs with a glyph and a word, and Search on its own.
    static func musicTabBar(_ c: FixtureCanvas, theme: Theme, top: CGFloat) {
        c.fill(CGRect(x: 16, y: top, width: 290, height: 62), theme.dark ? .rgb(0x1C_1C_1E) : .rgb(0xF5_F5_F7), radius: 31)
        c.circle(center: CGPoint(x: 345, y: top + 31), radius: 31, theme.dark ? .rgb(0x1C_1C_1E) : .rgb(0xF5_F5_F7))
        let tabs = ["Home", "New", "Radio", "Library"]
        for (i, tab) in tabs.enumerated() {
            let x = 52 + CGFloat(i) * 72
            let color = i == 3 ? musicRed : theme.secondary
            c.circle(center: CGPoint(x: x, y: top + 22), radius: 9, color)
            c.text(tab, x: x, top: top + 36, size: 10, weight: .medium, color: color, align: .center)
        }
        c.circle(center: CGPoint(x: 343, y: top + 29), radius: 8, theme.secondary)
        c.circle(center: CGPoint(x: 343, y: top + 29), radius: 5.5, theme.dark ? .rgb(0x1C_1C_1E) : .rgb(0xF5_F5_F7))
    }

    /// The mini player over the list: a glass bar with a cover, what's playing (or "Not Playing") and two glyphs.
    static func miniPlayer(_ c: FixtureCanvas, theme: Theme, top: CGFloat, playing: Song?) {
        c.fill(CGRect(x: 0, y: top - 6, width: c.width, height: 140), theme.background)
        c.fill(CGRect(x: 16, y: top, width: 361, height: 52), theme.dark ? .rgb(0x1C_1C_1E) : .rgb(0xF5_F5_F7), radius: 26)
        c.cover(CGRect(x: 26, y: top + 8, width: 36, height: 36), seed: 5, radius: 6)
        c.text(playing?.title ?? "Not Playing", x: 72, top: top + 16, size: 15, weight: .medium, color: theme.label)
        c.fill(CGRect(x: 318, y: top + 18, width: 4, height: 16), theme.label)
        c.fill(CGRect(x: 326, y: top + 18, width: 4, height: 16), theme.label)
        c.fill(CGRect(x: 346, y: top + 18, width: 14, height: 16), theme.label, radius: 2)
    }

    /// An explicit badge: a small rounded square with an "E".
    static func explicitBadge(_ c: FixtureCanvas, x: CGFloat, top: CGFloat, side: CGFloat, fill: CGColor, ink: CGColor) {
        c.fill(CGRect(x: x, y: top, width: side, height: side), fill, radius: 2.5)
        c.text("E", x: x + side / 2, top: top + side * 0.12, size: side * 0.68, weight: .bold, color: ink, align: .center)
    }

    // MARK: - Apple Music, iPhone

    /// One Apple Music row: cover, title (with an explicit badge after it), the artist under it, the more
    /// button, and the hairline. `showArtist` false leaves the artist line under the bar that covers it.
    @discardableResult
    static func appleMusicRow(_ c: FixtureCanvas, _ song: Song, seed: Int, top: CGFloat, theme: Theme, coverWord: String? = nil) -> Row {
        c.cover(CGRect(x: 20, y: top + 4, width: 48, height: 48), seed: seed, radius: 5, word: coverWord)
        let badge: CGFloat = song.explicit ? 22 : 0
        let title = c.text(song.title, x: 80, top: top + 10, size: 16, color: theme.label, maxWidth: 263 - badge)
        if song.explicit {
            let width = FixtureCanvas.width(title == song.title ? title : title + "\u{2026}", size: 16, weight: .regular)
            explicitBadge(c, x: 80 + width + 6, top: top + 13, side: 13, fill: theme.secondary, ink: theme.background)
        }
        c.text(song.artist, x: 80, top: top + 31, size: 13, color: theme.secondary, maxWidth: 263)
        moreDots(c, centerX: 365, y: top + 28, theme.label)
        c.fill(CGRect(x: 80, y: top + 55.5, width: c.width - 80, height: 0.5), theme.hairline)
        return Row(line: line(title, song.artist))
    }

    /// The top of a playlist in Apple Music, light: the cover, name, curator, Play and Shuffle, five rows,
    /// the sixth's title showing over the mini player, and the tab bar.
    static func appleMusicPhoneTop() -> Drawn {
        let theme = Theme.light
        let c = phone(theme)
        statusBar(c, theme.label)
        glassButton(c, center: CGPoint(x: 38, y: 78), theme: theme)
        chevron(c, x: 34, y: 78, theme.label)
        glassButton(c, center: CGPoint(x: 355, y: 78), theme: theme)
        moreDots(c, centerX: 355, y: 78, theme.label)
        c.cover(CGRect(x: 101.5, y: 62, width: 190, height: 190), seed: 9, radius: 10, word: "NIGHT")
        c.text("Late Night Set", x: c.width / 2, top: 262, size: 22, weight: .bold, color: theme.label, align: .center)
        c.text("Starhop Demo", x: c.width / 2, top: 290, size: 20, color: musicRed, align: .center)
        c.text("Updated Tuesday", x: c.width / 2, top: 318, size: 13, color: theme.secondary, align: .center)
        for (i, word) in ["Play", "Shuffle"].enumerated() {
            let x = 20 + CGFloat(i) * 183
            c.fill(CGRect(x: x, y: 344, width: 170, height: 44), theme.fill, radius: 12)
            c.fill(CGRect(x: x + 52 - CGFloat(i) * 12, y: 358, width: 12, height: 16), musicRed, radius: 2)
            c.text(word, x: x + 92 - CGFloat(i) * 6, top: 356, size: 17, weight: .semibold, color: musicRed, align: .center)
        }
        var rows: [Row] = []
        for i in 0..<6 {
            rows.append(appleMusicRow(c, song(i + 7), seed: i, top: 400 + CGFloat(i) * 56, theme: theme, coverWord: i == 2 ? "VOL 2" : nil))
        }
        // The sixth row's artist is under the mini player: only its title is there to read, with its length at
        // the end of the line. A title alone with nothing on its row to say it's a track (a number, a length,
        // a key or BPM) isn't read as a song, so this row shows its length.
        c.text(song(12).time, x: 345, top: 400 + 5 * 56 + 12, size: 13, color: theme.secondary, align: .right)
        rows[5] = Row(line: song(12).title)
        miniPlayer(c, theme: theme, top: 712, playing: nil)
        musicTabBar(c, theme: theme, top: 782)
        return Drawn(
            fixture: Fixture(name: "apple-music-iphone-light", layout: "two-line rows, header", device: "iPhone", appearance: theme.appearance, images: [], rows: rows),
            images: [c]
        )
    }

    /// Two screenshots of one long Apple Music playlist, dark, scrolled: rows 1 to 10 and the 11th's title
    /// over the mini player, then rows 8 to 16 (three rows again, and the 11th in full) under an artist line
    /// peeking out below the bar, with the count at the end and a song playing in the mini player.
    static func appleMusicPhoneScrolled() -> Drawn {
        let theme = Theme.dark
        let list = (0..<16).map { song($0 + 14) }
        func page(firstRow: Int, top: CGFloat, count: Int, playing: Song?, footer: Bool) -> FixtureCanvas {
            let c = phone(theme)
            // The row above the first, scrolled under the bar: its artist line shows below the bar.
            if firstRow > 0 {
                appleMusicRow(c, list[firstRow - 1], seed: firstRow - 1, top: top - 56, theme: theme)
            }
            for k in 0..<count {
                appleMusicRow(c, list[firstRow + k], seed: firstRow + k, top: top + CGFloat(k) * 56, theme: theme)
            }
            if footer {
                c.text("16 songs, 1 hour 28 minutes", x: 20, top: top + CGFloat(count) * 56 + 14, size: 13, color: theme.secondary)
            }
            c.fill(CGRect(x: 0, y: 0, width: c.width, height: 98), theme.background)
            statusBar(c, theme.label)
            chevron(c, x: 22, y: 72, musicRed)
            c.text("Late Night Set", x: c.width / 2, top: 62, size: 17, weight: .semibold, color: theme.label, align: .center)
            moreDots(c, centerX: 365, y: 72, musicRed)
            miniPlayer(c, theme: theme, top: 702, playing: playing)
            musicTabBar(c, theme: theme, top: 782)
            return c
        }
        // Page 1: rows 1-10 from y 104, and row 11 at 664: title 674-693 shows, artist (695) is under the
        // mini player, which covers from 696.
        let first = page(firstRow: 0, top: 104, count: 11, playing: nil, footer: false)
        // Page 2: rows 8-16 from y 124; row 7's artist (99-115) peeks out under the bar (98).
        let second = page(firstRow: 7, top: 124, count: 9, playing: song(2), footer: true)
        let rows = list.map { Row(line: line($0.title, $0.artist)) }
        return Drawn(
            fixture: Fixture(
                name: "apple-music-iphone-dark-scroll", layout: "two-line rows, two overlapping screenshots", device: "iPhone",
                appearance: theme.appearance, images: [], rows: rows
            ),
            images: [first, second]
        )
    }

    // MARK: - Spotify-style, iPhone

    static let spotifyBackground = CGColor.rgb(0x12_12_12)
    static let spotifyGrey = CGColor.rgb(0xB3_B3_B3)
    static let spotifyGreen = CGColor.rgb(0x1E_D7_60)

    /// A Spotify-style row: cover, title, and under it the explicit badge then the artist.
    @discardableResult
    static func spotifyRow(_ c: FixtureCanvas, _ song: Song, seed: Int, top: CGFloat, coverWord: String? = nil) -> Row {
        c.cover(CGRect(x: 16, y: top + 8, width: 48, height: 48), seed: seed + 3, radius: 0, word: coverWord)
        let title = c.text(song.title, x: 76, top: top + 12, size: 16, color: .rgb(0xFF_FF_FF), maxWidth: 265)
        var x: CGFloat = 76
        if song.explicit {
            explicitBadge(c, x: 76, top: top + 37, side: 15, fill: spotifyGrey, ink: spotifyBackground)
            x += 21
        }
        c.text(song.artist, x: x, top: top + 36, size: 14, color: spotifyGrey, maxWidth: 265)
        moreDots(c, centerX: 366, y: top + 32, spotifyGrey)
        return Row(line: line(title, song.artist))
    }

    static func spotifyTabBar(_ c: FixtureCanvas, top: CGFloat) {
        c.gradient(CGRect(x: 0, y: top, width: c.width, height: c.height - top), top: .rgb(0x12_12_12, alpha: 0.9), bottom: .rgb(0x00_00_00))
        for (i, tab) in ["Home", "Search", "Your Library", "Create"].enumerated() {
            let x = 50 + CGFloat(i) * 98
            c.circle(center: CGPoint(x: x, y: top + 26), radius: 10, i == 2 ? .rgb(0xFF_FF_FF) : spotifyGrey)
            c.text(tab, x: x, top: top + 42, size: 10, color: i == 2 ? .rgb(0xFF_FF_FF) : spotifyGrey, align: .center)
        }
    }

    static func spotifyMiniPlayer(_ c: FixtureCanvas, top: CGFloat) {
        c.fill(CGRect(x: 0, y: top - 6, width: c.width, height: 66), spotifyBackground)
        c.fill(CGRect(x: 8, y: top, width: 377, height: 56), .rgb(0x4A_2C_3A), radius: 6)
        c.cover(CGRect(x: 16, y: top + 8, width: 40, height: 40), seed: 2, radius: 4)
        c.text("Velvet Static", x: 66, top: top + 10, size: 13, weight: .bold, color: .rgb(0xFF_FF_FF))
        c.text("Cass Ondine", x: 66, top: top + 29, size: 13, color: spotifyGrey)
        c.fill(CGRect(x: 346, y: top + 19, width: 5, height: 18), .rgb(0xFF_FF_FF))
        c.fill(CGRect(x: 356, y: top + 19, width: 5, height: 18), .rgb(0xFF_FF_FF))
    }

    /// The top of a Spotify-style playlist: cover, name, owner, length, the controls, four rows, the fifth's
    /// title over the mini player, which shows a song with its artist.
    static func spotifyPhoneTop() -> Drawn {
        let c = FixtureCanvas(pixelWidth: 1179, pixelHeight: 2556, scale: 3, background: spotifyBackground)
        c.gradient(CGRect(x: 0, y: 0, width: c.width, height: 380), top: .rgb(0x2E_5A_6E), bottom: spotifyBackground)
        statusBar(c, .rgb(0xFF_FF_FF))
        chevron(c, x: 20, y: 72, .rgb(0xFF_FF_FF))
        c.cover(CGRect(x: 106.5, y: 60, width: 180, height: 180), seed: 4, radius: 0)
        c.text("Warehouse Warmup", x: 16, top: 254, size: 24, weight: .bold, color: .rgb(0xFF_FF_FF))
        c.circle(center: CGPoint(x: 26, y: 298), radius: 10, .rgb(0xE9_A1_3B))
        c.text("Starhop Demo", x: 42, top: 290, size: 13, weight: .bold, color: .rgb(0xFF_FF_FF))
        c.text("1 hr 12 min", x: 16, top: 316, size: 13, color: spotifyGrey)
        for i in 0..<3 {
            c.circle(center: CGPoint(x: 30 + CGFloat(i) * 40, y: 362), radius: 11, spotifyGrey)
        }
        c.circle(center: CGPoint(x: 351, y: 362), radius: 26, spotifyGreen)
        c.fill(CGRect(x: 345, y: 352, width: 14, height: 20), .rgb(0x00_00_00), radius: 2)
        var rows: [Row] = []
        for i in 0..<5 {
            rows.append(spotifyRow(c, song(i), seed: i, top: 400 + CGFloat(i) * 64, coverWord: i == 1 ? "LUMEN" : nil))
        }
        // The fifth row's artist is under the mini player; its length at the end of the line says it's a track.
        c.text(song(4).time, x: 345, top: 400 + 4 * 64 + 14, size: 13, color: spotifyGrey, align: .right)
        rows[4] = Row(line: song(4).title)
        spotifyMiniPlayer(c, top: 694)
        spotifyTabBar(c, top: 752)
        return Drawn(
            fixture: Fixture(name: "spotify-iphone-dark-top", layout: "two-line rows, explicit badge before the artist", device: "iPhone", appearance: "dark", images: [], rows: rows),
            images: [c]
        )
    }

    /// The end of a Spotify-style playlist: seven rows under the compact bar, then "Recommended Songs" with
    /// two songs that aren't in the playlist and their Add buttons.
    static func spotifyPhoneEnd() -> Drawn {
        let c = FixtureCanvas(pixelWidth: 1179, pixelHeight: 2556, scale: 3, background: spotifyBackground)
        var rows: [Row] = []
        for i in 0..<7 {
            rows.append(spotifyRow(c, song(i + 5), seed: i + 5, top: 104 + CGFloat(i) * 64))
        }
        c.text("Recommended Songs", x: 16, top: 570, size: 20, weight: .bold, color: .rgb(0xFF_FF_FF))
        c.text("Based on what's in this playlist", x: 16, top: 598, size: 13, color: spotifyGrey)
        for i in 0..<2 {
            let top = 622 + CGFloat(i) * 64
            spotifyRow(c, song(20 + i), seed: 20 + i, top: top)
            c.fill(CGRect(x: 318, y: top + 18, width: 58, height: 28), .rgb(0x12_12_12), radius: 14)
            c.text("Add", x: 347, top: top + 24, size: 13, weight: .bold, color: .rgb(0xFF_FF_FF), align: .center)
        }
        c.fill(CGRect(x: 0, y: 0, width: c.width, height: 98), .rgb(0x23_3A_45))
        statusBar(c, .rgb(0xFF_FF_FF))
        chevron(c, x: 20, y: 72, .rgb(0xFF_FF_FF))
        c.text("Warehouse Warmup", x: c.width / 2, top: 62, size: 16, weight: .bold, color: .rgb(0xFF_FF_FF), align: .center)
        c.circle(center: CGPoint(x: 360, y: 72), radius: 18, spotifyGreen)
        spotifyMiniPlayer(c, top: 694)
        spotifyTabBar(c, top: 752)
        return Drawn(
            fixture: Fixture(name: "spotify-iphone-dark-end", layout: "two-line rows, recommended section", device: "iPhone", appearance: "dark", images: [], rows: rows),
            images: [c]
        )
    }

    // MARK: - iPad tables

    static func pad(_ background: CGColor) -> FixtureCanvas {
        FixtureCanvas(pixelWidth: 2388, pixelHeight: 1668, scale: 2, background: background)
    }

    static func padStatusBar(_ c: FixtureCanvas, _ color: CGColor) {
        c.text("9:41  Tue 1 Dec", x: 24, top: 6, size: 13, weight: .semibold, color: color)
        c.fill(CGRect(x: c.width - 50, y: 9, width: 26, height: 12), color, radius: 3.5)
    }

    /// A rekordbox-style browser, dark: a toolbar, the tree of playlists down the side, and a table with
    /// #, Track Title, Artist, BPM, Key, Time and Date Added. One title is too long for its column.
    static func rekordboxPad() -> Drawn {
        let c = pad(.rgb(0x1A_1A_1A))
        padStatusBar(c, .rgb(0xFF_FF_FF))
        c.fill(CGRect(x: 0, y: 28, width: c.width, height: 44), .rgb(0x26_26_26))
        c.text("Browse", x: 24, top: 41, size: 13, weight: .semibold, color: .rgb(0xFF_FF_FF))
        c.text("Edit", x: 96, top: 41, size: 13, color: .rgb(0x9A_9A_9A))
        c.fill(CGRect(x: 820, y: 36, width: 300, height: 28), .rgb(0x33_33_33), radius: 6)
        c.text("Search", x: 846, top: 42, size: 13, color: .rgb(0x80_80_80))
        // The tree.
        c.fill(CGRect(x: 0, y: 72, width: 230, height: c.height - 72), .rgb(0x20_20_20))
        let tree: [(String, Bool, CGFloat)] = [
            ("Collection", false, 16), ("Playlists", true, 16), ("Late Night Set", false, 32), ("Warmup Tools", false, 32),
            ("Peak Time", false, 32), ("Histories", true, 16), ("Tags", true, 16), ("Devices", true, 16),
        ]
        for (i, item) in tree.enumerated() {
            let top = 84 + CGFloat(i) * 34
            if i == 2 { c.fill(CGRect(x: 6, y: top - 4, width: 218, height: 28), .rgb(0x3A_3A_3A), radius: 4) }
            c.text(item.0, x: item.2, top: top, size: 14, weight: item.1 ? .semibold : .regular, color: item.1 ? .rgb(0x9A_9A_9A) : .rgb(0xE0_E0_E0))
        }
        // The table.
        let columns: [(String, CGFloat)] = [("#", 246), ("Track Title", 290), ("Artist", 640), ("BPM", 880), ("Key", 960), ("Time", 1020), ("Date Added", 1090)]
        c.fill(CGRect(x: 230, y: 72, width: c.width - 230, height: 28), .rgb(0x2A_2A_2A))
        for (name, x) in columns {
            c.text(name, x: x, top: 79, size: 12, weight: .semibold, color: .rgb(0xA0_A0_A0))
        }
        let keyColors: [CGColor] = [.rgb(0x7F_E0_9A), .rgb(0x8F_C8_FF), .rgb(0xFF_C0_7A), .rgb(0xE6_9C_FF)]
        var rows: [Row] = []
        for i in 0..<20 {
            let s = song(i + 9)
            let top = 100 + CGFloat(i) * 26
            c.fill(CGRect(x: 230, y: top, width: c.width - 230, height: 26), i == 3 ? .rgb(0x2D_4F_7C) : (i.isMultiple(of: 2) ? .rgb(0x1A_1A_1A) : .rgb(0x20_20_20)))
            let text = CGColor.rgb(0xF0_F0_F0)
            c.text("\(i + 1)", x: 270, top: top + 6, size: 13, color: .rgb(0x9A_9A_9A), align: .right)
            let title = c.text(s.title, x: 290, top: top + 6, size: 13, color: text, maxWidth: 336)
            let artist = c.text(s.artist, x: 640, top: top + 6, size: 13, color: text, maxWidth: 226)
            c.text(s.bpm, x: 880, top: top + 6, size: 13, color: text)
            c.text(s.key, x: 960, top: top + 6, size: 13, weight: .semibold, color: keyColors[i % keyColors.count])
            c.text(s.time.count == 4 ? "0" + s.time : s.time, x: 1020, top: top + 6, size: 13, color: text)
            c.text("2026-11-\(String(format: "%02d", 2 + i))", x: 1090, top: top + 6, size: 13, color: .rgb(0x9A_9A_9A))
            rows.append(Row(line: line(title, artist), bpm: s.bpm, key: s.key))
        }
        return Drawn(
            fixture: Fixture(name: "rekordbox-ipad-dark", layout: "table with a header, sidebar", device: "iPad", appearance: "dark", images: [], rows: rows),
            images: [c]
        )
    }

    /// A djay-style library, dark: sources down the side, a search field, and a table with a cover, Title,
    /// Artist, BPM, Key (musical) and Time.
    static func djayPad() -> Drawn {
        let c = pad(.rgb(0x10_10_12))
        padStatusBar(c, .rgb(0xFF_FF_FF))
        c.fill(CGRect(x: 0, y: 28, width: 250, height: c.height - 28), .rgb(0x18_18_1B))
        for (i, item) in ["Apple Music", "Playlists", "Files", "History", "Recordings"].enumerated() {
            let top = 70 + CGFloat(i) * 40
            if i == 1 { c.fill(CGRect(x: 10, y: top - 8, width: 230, height: 32), .rgb(0x2C_2C_33), radius: 8) }
            c.circle(center: CGPoint(x: 34, y: top + 8), radius: 8, .rgb(0x6E_6E_78))
            c.text(item, x: 52, top: top, size: 15, color: .rgb(0xE6_E6_EA))
        }
        c.fill(CGRect(x: 270, y: 44, width: 420, height: 34), .rgb(0x22_22_27), radius: 10)
        c.text("Search", x: 300, top: 53, size: 15, color: .rgb(0x70_70_78))
        c.text("Sunset Selects", x: 270, top: 92, size: 22, weight: .bold, color: .rgb(0xFF_FF_FF))
        let header: [(String, CGFloat)] = [("Title", 314), ("Artist", 660), ("BPM", 900), ("Key", 970), ("Time", 1050)]
        for (name, x) in header {
            c.text(name, x: x, top: 130, size: 12, weight: .semibold, color: .rgb(0x86_86_8E))
        }
        c.fill(CGRect(x: 262, y: 149, width: c.width - 262, height: 0.5), .rgb(0x33_33_38))
        let musical = ["8A": "Am", "5A": "Cm", "9B": "G", "10A": "Bm", "4A": "Fm", "11B": "A", "6A": "Gm", "2B": "Gb",
                       "7A": "Dm", "3A": "Bbm", "12A": "C#m", "8B": "C", "1A": "Abm", "9A": "Em", "4B": "Ab", "6B": "Bb",
                       "11A": "F#m", "5B": "Eb", "10B": "D", "2A": "Ebm", "7B": "F", "3B": "Db", "12B": "E", "1B": "B"]
        var rows: [Row] = []
        for i in 0..<14 {
            let s = song(i + 3)
            let top = 152 + CGFloat(i) * 44
            if i.isMultiple(of: 2) { c.fill(CGRect(x: 262, y: top, width: c.width - 262, height: 44), .rgb(0x15_15_18)) }
            c.cover(CGRect(x: 270, y: top + 6, width: 32, height: 32), seed: i + 2, radius: 3, word: i == 4 ? "EP" : nil)
            let title = c.text(s.title, x: 314, top: top + 13, size: 14, color: .rgb(0xF2_F2_F5), maxWidth: 330)
            let artist = c.text(s.artist, x: 660, top: top + 13, size: 14, color: .rgb(0x9A_9A_A0), maxWidth: 220)
            let bpm = String(s.bpm.prefix { $0 != "." })
            c.text(bpm, x: 900, top: top + 13, size: 14, color: .rgb(0xF2_F2_F5))
            let key = musical[s.key] ?? s.key
            c.text(key, x: 970, top: top + 13, size: 14, weight: .semibold, color: .rgb(0x5F_C9_F8))
            c.text(s.time, x: 1050, top: top + 13, size: 14, color: .rgb(0x9A_9A_A0))
            rows.append(Row(line: line(title, artist), bpm: bpm, key: key))
        }
        return Drawn(
            fixture: Fixture(name: "djay-ipad-dark", layout: "table with a header, covers", device: "iPad", appearance: "dark", images: [], rows: rows),
            images: [c]
        )
    }

    /// Apple Music on iPad, light: the sidebar, the playlist's header, and rows with title, artist, album and
    /// time in columns with no header over them.
    static func appleMusicPad() -> Drawn {
        let theme = Theme.light
        let c = pad(theme.background)
        c.fill(CGRect(x: 0, y: 0, width: 300, height: c.height), .rgb(0xF4_F4_F6))
        padStatusBar(c, theme.label)
        let side: [(String, Bool)] = [
            ("Search", false), ("Home", false), ("New", false), ("Radio", false), ("Library", true), ("Recently Added", false),
            ("Artists", false), ("Albums", false), ("Songs", false), ("Playlists", true), ("Late Night Set", false), ("Sunday Records", false),
        ]
        for (i, item) in side.enumerated() {
            let top = 60 + CGFloat(i) * 38 + (i >= 4 ? 16 : 0) + (i >= 9 ? 16 : 0)
            if i == 11 { c.fill(CGRect(x: 12, y: top - 7, width: 276, height: 32), .rgb(0xE3_E3_E8), radius: 8) }
            if item.1 {
                c.text(item.0, x: 24, top: top, size: 15, weight: .bold, color: theme.label)
            } else {
                c.circle(center: CGPoint(x: 34, y: top + 9), radius: 8, musicRed)
                c.text(item.0, x: 54, top: top, size: 16, color: theme.label)
            }
        }
        c.cover(CGRect(x: 330, y: 50, width: 180, height: 180), seed: 6, radius: 8)
        c.text("Sunday Records", x: 536, top: 96, size: 28, weight: .bold, color: theme.label)
        c.text("Starhop Demo", x: 536, top: 134, size: 20, color: musicRed)
        c.text("Updated 3 days ago", x: 536, top: 164, size: 13, color: theme.secondary)
        for (i, word) in ["Play", "Shuffle"].enumerated() {
            let x = 536 + CGFloat(i) * 150
            c.fill(CGRect(x: x, y: 194, width: 136, height: 38), theme.fill, radius: 10)
            c.text(word, x: x + 68, top: 203, size: 16, weight: .semibold, color: musicRed, align: .center)
        }
        var rows: [Row] = []
        for i in 0..<12 {
            let s = song(i + 20)
            let top = 262 + CGFloat(i) * 46
            c.cover(CGRect(x: 330, y: top + 6, width: 34, height: 34), seed: i + 1, radius: 4)
            let badge: CGFloat = s.explicit ? 20 : 0
            let title = c.text(s.title, x: 378, top: top + 13, size: 15, color: theme.label, maxWidth: 260 - badge)
            if s.explicit {
                let width = FixtureCanvas.width(title == s.title ? title : title + "\u{2026}", size: 15, weight: .regular)
                explicitBadge(c, x: 378 + width + 6, top: top + 16, side: 12, fill: theme.secondary, ink: theme.background)
            }
            let artist = c.text(s.artist, x: 660, top: top + 13, size: 15, color: theme.secondary, maxWidth: 200)
            c.text(s.album, x: 880, top: top + 13, size: 15, color: theme.secondary, maxWidth: 200)
            c.text(s.time, x: 1150, top: top + 13, size: 15, color: theme.secondary, align: .right)
            c.fill(CGRect(x: 378, y: top + 45.5, width: c.width - 378, height: 0.5), theme.hairline)
            rows.append(Row(line: line(title, artist)))
        }
        return Drawn(
            fixture: Fixture(name: "apple-music-ipad-light", layout: "columns with no header, album column", device: "iPad", appearance: theme.appearance, images: [], rows: rows),
            images: [c]
        )
    }

    // MARK: - Notes

    /// Draws a numbered line with a hanging indent, wrapping at words onto as many lines as it needs, as
    /// Notes does. Returns the top of the next line.
    static func numberedLine(
        _ c: FixtureCanvas, number: String, text: String, top: CGFloat, numberRight: CGFloat, textX: CGFloat, color: CGColor
    ) -> CGFloat {
        c.text(number, x: numberRight, top: top, size: 17, color: color, align: .right)
        let room = c.width - textX - 20
        var rest = text.split(separator: " ").map(String.init)
        var top = top
        while !rest.isEmpty {
            var words: [String] = []
            while let next = rest.first,
                  words.isEmpty || FixtureCanvas.width((words + [next]).joined(separator: " "), size: 17, weight: .regular) <= room {
                words.append(rest.removeFirst())
            }
            c.text(words.joined(separator: " "), x: textX, top: top, size: 17, color: color)
            top += 22
        }
        return top
    }

    static func notesChrome(_ c: FixtureCanvas, theme: Theme, date: String, title: String) {
        let yellow = CGColor.rgb(0xE5_A8_00)
        statusBar(c, theme.label)
        glassButton(c, center: CGPoint(x: 38, y: 78), theme: theme)
        chevron(c, x: 34, y: 78, yellow)
        glassButton(c, center: CGPoint(x: 355, y: 78), theme: theme)
        moreDots(c, centerX: 355, y: 78, yellow)
        c.text(date, x: c.width / 2, top: 112, size: 13, color: theme.secondary, align: .center)
        c.text(title, x: 20, top: 136, size: 28, weight: .bold, color: theme.label)
        // The toolbar at the foot: glyphs only.
        for i in 0..<5 {
            c.circle(center: CGPoint(x: 40 + CGFloat(i) * 78, y: 800), radius: 10, yellow)
        }
    }

    /// A numbered list in Notes, light: "1. Title - Artist", one line long enough to wrap.
    static func notesNumbered() -> Drawn {
        let theme = Theme.light
        let c = phone(theme)
        notesChrome(c, theme: theme, date: "1 December 2026 at 21:04", title: "Saturday at Lumen")
        var rows: [Row] = []
        var top: CGFloat = 184
        for i in 0..<18 {
            let s = song(i + 1)
            var text = line(s.title, s.artist)
            if i == 8 { text = "The Longest Night of the Year Keeps Calling - Velia Marchetti (Extended Mix)" }
            top = numberedLine(c, number: "\(i + 1).", text: text, top: top, numberRight: 44, textX: 50, color: theme.label)
            rows.append(Row(line: text))
        }
        return Drawn(
            fixture: Fixture(name: "notes-iphone-light-numbered", layout: "one line each, \"1. Title - Artist\"", device: "iPhone", appearance: theme.appearance, images: [], rows: rows),
            images: [c]
        )
    }

    /// A DJ's tracklist in Notes, dark: "01 Artist - Title", an en dash on one line, a wrapped line, and a
    /// "Second hour" header between two blocks.
    static func notesTracklist() -> Drawn {
        let theme = Theme.dark
        let c = phone(theme)
        notesChrome(c, theme: theme, date: "28 November 2026 at 23:58", title: "Lumen Hall 28.11.")
        var rows: [Row] = []
        var top: CGFloat = 184
        for i in 0..<16 {
            if i == 8 {
                top += 12
                c.text("Second hour", x: 20, top: top, size: 17, weight: .semibold, color: theme.label)
                top += 34
            }
            let s = song(i + 16)
            var text = "\(s.artist) - \(s.title)"
            if i == 4 { text = "\(s.artist) \u{2013} \(s.title)" }
            if i == 11 { text = "Velia Marchetti & Kestrel Moss - Riverbank Strobe (Tide Index Extended Remix)" }
            top = numberedLine(c, number: String(format: "%02d", i + 1), text: text, top: top, numberRight: 42, textX: 52, color: theme.label)
            rows.append(Row(line: text.replacingOccurrences(of: "\u{2013}", with: "-")))
        }
        return Drawn(
            fixture: Fixture(name: "notes-iphone-dark-tracklist", layout: "one line each, \"01 Artist - Title\"", device: "iPhone", appearance: theme.appearance, images: [], rows: rows),
            images: [c]
        )
    }

    // MARK: - Screens that aren't songs

    /// Draws `text` wrapped at words into `width`, a line every `lineHeight`. Returns the lines and the top of
    /// the line after them.
    @discardableResult
    static func wrapped(
        _ c: FixtureCanvas, _ text: String, x: CGFloat, top: CGFloat, width: CGFloat, size: CGFloat, weight: NSFont.Weight = .regular,
        color: CGColor, lineHeight: CGFloat, draw: Bool = true
    ) -> (lines: [String], bottom: CGFloat) {
        var rest = text.split(separator: " ").map(String.init)
        var lines: [String] = []
        while !rest.isEmpty {
            var words: [String] = []
            while let next = rest.first,
                  words.isEmpty || FixtureCanvas.width((words + [next]).joined(separator: " "), size: size, weight: weight) <= width {
                words.append(rest.removeFirst())
            }
            lines.append(words.joined(separator: " "))
        }
        if draw {
            for (i, line) in lines.enumerated() {
                c.text(line, x: x, top: top + CGFloat(i) * lineHeight, size: size, weight: weight, color: color)
            }
        }
        return (lines, top + CGFloat(lines.count) * lineHeight)
    }

    /// A row's glyph at its end, as SF Symbols draws them: a disclosure chevron, the arrow of a link that
    /// leaves the app, or a gift.
    enum Glyph { case chevron, arrow, gift }

    static func glyph(_ c: FixtureCanvas, _ glyph: Glyph, x: CGFloat, y: CGFloat, _ color: CGColor) {
        switch glyph {
        case .chevron:
            c.stroke(from: CGPoint(x: x - 3, y: y - 6), to: CGPoint(x: x + 3, y: y), color, width: 2)
            c.stroke(from: CGPoint(x: x + 3, y: y), to: CGPoint(x: x - 3, y: y + 6), color, width: 2)
        case .arrow:
            c.stroke(from: CGPoint(x: x - 5, y: y + 5), to: CGPoint(x: x + 5, y: y - 5), color, width: 2)
            c.stroke(from: CGPoint(x: x - 2, y: y - 5), to: CGPoint(x: x + 5, y: y - 5), color, width: 2)
            c.stroke(from: CGPoint(x: x + 5, y: y - 5), to: CGPoint(x: x + 5, y: y + 2), color, width: 2)
        case .gift:
            c.fill(CGRect(x: x - 7, y: y - 3, width: 14, height: 10), color, radius: 2)
            c.fill(CGRect(x: x - 8, y: y - 6, width: 16, height: 4), color, radius: 1)
            c.circle(center: CGPoint(x: x - 3, y: y - 8), radius: 2.5, color)
            c.circle(center: CGPoint(x: x + 3, y: y - 8), radius: 2.5, color)
        }
    }

    /// Starhop's own colours for About: night navy under grouped rows on `surface1`, `ink1` words, `ink2` for
    /// the quiet lines and `ink3` for the glyphs.
    struct AboutTheme {
        var background: CGColor
        var surface: CGColor
        var ink1: CGColor
        var ink2: CGColor
        var ink3: CGColor
        var gold: CGColor
        var hairline: CGColor
        var dark: Bool

        // Light night navy is F5F7FB; the PNG's 16 levels would make that cyan, so a grey that rounds to grey.
        static let light = AboutTheme(
            background: .rgb(0xF0_F1_F5), surface: .rgb(0xFF_FF_FF), ink1: .rgb(0x14_1A_24), ink2: .rgb(0x51_58_66),
            ink3: .rgb(0x80_86_93), gold: .rgb(0x8D_5E_04), hairline: .rgb(0xDD_E0_E6), dark: false
        )
        static let dark = AboutTheme(
            background: .rgb(0x06_09_11), surface: .rgb(0x0E_14_20), ink1: .rgb(0xE8_EC_F4), ink2: .rgb(0xA5_AB_B8),
            ink3: .rgb(0x6F_75_81), gold: .rgb(0xF7_B8_3D), hairline: .rgb(0x24_2B_38), dark: true
        )
    }

    /// A settings page: Starhop's About sheet, the screen whose rows were once read as seven songs. The
    /// sheet's bar (About, Done), the icon, the name, the version and the plan line centred under them, then
    /// grouped one-line rows with a chevron, an arrow or a gift at their end, a section header over the
    /// purchase rows and a footer line under them, and the non-affiliation footnote at the foot. Light and
    /// dark; nothing on it is a song.
    static func settingsPhone() -> Drawn {
        func page(_ theme: AboutTheme) -> FixtureCanvas {
            let c = FixtureCanvas(pixelWidth: 1179, pixelHeight: 2556, scale: 3, background: theme.background)
            statusBar(c, theme.ink1)
            c.text("About", x: c.width / 2, top: 62, size: 17, weight: .semibold, color: theme.ink1, align: .center)
            c.fill(CGRect(x: 307, y: 56, width: 70, height: 34), theme.dark ? .rgb(0x1A_21_2E) : .rgb(0xE6_E9_EF), radius: 17)
            c.text("Done", x: 342, top: 62, size: 17, weight: .semibold, color: theme.ink1, align: .center)
            // The icon over the name, the version and the plan line.
            c.cover(CGRect(x: 166.5, y: 108, width: 60, height: 60), seed: 7, radius: 14)
            c.text("Starhop", x: c.width / 2, top: 180, size: 24, weight: .semibold, color: theme.ink1, align: .center)
            c.text("Version 1.0.1 (1172)", x: c.width / 2, top: 214, size: 15, color: theme.ink2, align: .center)
            let plan = "Free plan, 12 of 20 transitions.", see = "See Plans"
            let planWidth = FixtureCanvas.width(plan, size: 15, weight: .regular)
            let seeWidth = FixtureCanvas.width(see, size: 15, weight: .semibold)
            let planX = (c.width - planWidth - 5 - seeWidth) / 2
            c.text(plan, x: planX, top: 236, size: 15, color: theme.ink2)
            c.text(see, x: planX + planWidth + 5, top: 236, size: 15, weight: .semibold, color: theme.gold)

            let rowHeight: CGFloat = 48
            /// One group of rows; returns its bottom.
            func group(_ rows: [(String, Glyph)], top: CGFloat) -> CGFloat {
                c.fill(CGRect(x: 16, y: top, width: c.width - 32, height: rowHeight * CGFloat(rows.count)), theme.surface, radius: 20)
                for (i, (title, mark)) in rows.enumerated() {
                    let rowTop = top + CGFloat(i) * rowHeight
                    if i > 0 { c.fill(CGRect(x: 36, y: rowTop, width: c.width - 52, height: 0.5), theme.hairline) }
                    c.text(title, x: 36, top: rowTop + 14, size: 17, color: theme.ink1)
                    glyph(c, mark, x: 356, y: rowTop + rowHeight / 2, theme.ink3)
                }
                return top + rowHeight * CGFloat(rows.count)
            }
            var top = group([("Give a Friend Two Weeks of Pro", .gift)], top: 276)
            top = group([("Support", .arrow), ("Privacy Policy", .arrow), ("Terms of Use", .arrow)], top: top + 24)
            c.text("PURCHASES", x: 36, top: top + 22, size: 13, color: theme.ink2)
            top = group([("Restore Purchases", .chevron), ("Redeem Code", .chevron), ("Manage Subscriptions", .arrow)], top: top + 42)
            c.text("Nothing to restore on this Apple Account.", x: 36, top: top + 7, size: 13, color: theme.ink2)
            top = group([("Acknowledgments", .chevron)], top: top + 40)
            wrapped(
                c, "djay, rekordbox, Shazam and Apple Music are trademarks of their owners. Starhop isn't affiliated with them.",
                x: 36, top: top + 24, width: c.width - 72, size: 13, color: theme.ink2, lineHeight: 18
            )
            return c
        }
        return Drawn(
            fixture: Fixture(
                name: "settings-iphone", layout: "a settings page: one-line rows with chevrons, a header, a footer line",
                device: "iPhone", appearance: "light and dark", images: [], rows: []
            ),
            images: [page(.light), page(.dark)],
            imageSuffixes: ["-light", "-dark"]
        )
    }

    /// A chat in Messages: the contact at the top, "Today 21:04" between the messages, grey bubbles on the left
    /// and blue on the right with sentences in them (some long enough to wrap), Delivered under the last one,
    /// and the field at the foot. Light and dark; nothing in it is a song.
    static func chatPhone() -> Drawn {
        let blue = CGColor.rgb(0x0A_84_FF)
        let messages: [(String, Bool)] = [
            ("hey are you still playing Lumen on Saturday?", false),
            ("yes, doors at 10 and I'm on at midnight", true),
            ("amazing. play that one from last time", false),
            ("the one with the piano at the end, everyone lost it", false),
            ("haha I know the one, it's in the set", true),
            ("can I bring Ana and her flatmates?", false),
            ("sure, I'll put you all on the list", true),
            ("you're the best", false),
            ("see you there", true),
        ]
        func page(_ theme: Theme) -> FixtureCanvas {
            let c = phone(theme)
            let received = theme.dark ? CGColor.rgb(0x26_26_28) : .rgb(0xE9_E9_EB)
            let bar = theme.dark ? CGColor.rgb(0x16_16_18) : .rgb(0xF7_F7_F8)
            var top: CGFloat = 172
            for (index, (text, sent)) in messages.enumerated() {
                if index == 5 {
                    c.text("Today 22:31", x: c.width / 2, top: top + 4, size: 11, color: theme.secondary, align: .center)
                    top += 30
                }
                let lines = wrapped(c, text, x: 0, top: 0, width: 236, size: 17, color: theme.label, lineHeight: 22, draw: false).lines
                let width = lines.map { FixtureCanvas.width($0, size: 17, weight: .regular) }.max() ?? 0
                let height = CGFloat(lines.count) * 22 + 14
                let x = sent ? c.width - 16 - width - 28 : 16
                c.fill(CGRect(x: x, y: top, width: width + 28, height: height), sent ? blue : received, radius: 18)
                for (i, line) in lines.enumerated() {
                    c.text(line, x: x + 14, top: top + 7 + CGFloat(i) * 22, size: 17, color: sent ? .rgb(0xFF_FF_FF) : theme.label)
                }
                top += height + (index + 1 < messages.count && messages[index + 1].1 == sent ? 3 : 10)
            }
            c.text("Delivered", x: c.width - 20, top: top - 6, size: 11, weight: .medium, color: theme.secondary, align: .right)
            // The bar over the top: back, the contact's picture and name, and the first time stamp under it.
            c.fill(CGRect(x: 0, y: 0, width: c.width, height: 124), bar)
            c.fill(CGRect(x: 0, y: 124, width: c.width, height: 0.5), theme.hairline)
            statusBar(c, theme.label)
            chevron(c, x: 20, y: 76, blue)
            c.gradient(CGRect(x: 171.5, y: 50, width: 50, height: 50), top: .rgb(0xA5_AB_B8), bottom: .rgb(0x6F_75_81), radius: 25)
            c.text("TL", x: c.width / 2, top: 61, size: 22, weight: .semibold, color: .rgb(0xFF_FF_FF), align: .center)
            c.text("Theo", x: c.width / 2 - 4, top: 104, size: 11, color: theme.label, align: .center)
            c.stroke(from: CGPoint(x: c.width / 2 + 16, y: 106), to: CGPoint(x: c.width / 2 + 19.5, y: 110), theme.secondary, width: 1.5)
            c.stroke(from: CGPoint(x: c.width / 2 + 19.5, y: 110), to: CGPoint(x: c.width / 2 + 16, y: 114), theme.secondary, width: 1.5)
            c.text("iMessage", x: c.width / 2, top: 134, size: 11, weight: .medium, color: theme.secondary, align: .center)
            c.text("Today 21:04", x: c.width / 2, top: 148, size: 11, color: theme.secondary, align: .center)
            // The field at the foot.
            c.fill(CGRect(x: 0, y: 768, width: c.width, height: c.height - 768), theme.background)
            c.circle(center: CGPoint(x: 34, y: 792), radius: 17, theme.fill)
            c.fill(CGRect(x: 33, y: 784, width: 2, height: 16), theme.secondary)
            c.fill(CGRect(x: 26, y: 791, width: 16, height: 2), theme.secondary)
            c.fill(CGRect(x: 60, y: 775, width: 317, height: 34), theme.background, radius: 17)
            c.context.setStrokeColor(theme.hairline)
            c.context.setLineWidth(1)
            c.context.addPath(CGPath(roundedRect: CGRect(x: 60, y: 775, width: 317, height: 34), cornerWidth: 17, cornerHeight: 17, transform: nil))
            c.context.strokePath()
            c.text("iMessage", x: 74, top: 783, size: 17, color: theme.secondary)
            c.fill(CGRect(x: c.width - 44, y: 784, width: 7, height: 13), theme.secondary, radius: 3.5)
            c.stroke(from: CGPoint(x: c.width - 40.5, y: 797), to: CGPoint(x: c.width - 40.5, y: 801), theme.secondary, width: 1.5)
            return c
        }
        return Drawn(
            fixture: Fixture(
                name: "chat-iphone", layout: "a chat: bubbles with sentences, time stamps", device: "iPhone",
                appearance: "light and dark", images: [], rows: []
            ),
            images: [page(.light), page(.dark)],
            imageSuffixes: ["-light", "-dark"]
        )
    }
}
#endif
