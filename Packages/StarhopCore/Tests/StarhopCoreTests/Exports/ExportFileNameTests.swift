import Foundation
import Testing
@testable import StarhopCore

@Suite("Export file names")
struct ExportFileNameTests {
    typealias Fixture = ExportFixture

    @Test("Each format's extension")
    func extensions() {
        #expect(ExportFormat.allCases.map(\.fileExtension) == ["txt", "csv", "m3u8", "xml"])
        #expect(ExportFileName.name(for: Fixture.friday(), as: .setSheet) == "Friday.txt")
        #expect(ExportFileName.name(for: Fixture.friday(), as: .csv) == "Friday.csv")
        #expect(ExportFileName.name(for: Fixture.friday(), as: .m3u8) == "Friday.m3u8")
        #expect(ExportFileName.name(for: Fixture.friday(), as: .rekordboxXML) == "Friday.xml")
    }

    @Test("A set with no name is named for the untitled name the app gave")
    func untitled() {
        #expect(ExportFileName.name(for: Fixture.friday(name: ""), as: .csv) == "Untitled.csv")
    }

    @Test("Slashes, backslashes and colons become hyphens; a space beside one keeps its spaces")
    func separators() {
        func name(_ text: String) -> String { ExportFileName.make(text, extension: "csv", fallback: "Set") }
        #expect(name("AC/DC night") == "AC-DC night.csv")
        #expect(name("Friday: late") == "Friday - late.csv")
        #expect(name("a / b") == "a - b.csv")
        #expect(name(#"C:\Music\set"#) == "C-Music-set.csv")
        #expect(name("1/2/3") == "1-2-3.csv")
        // A combining mark after a separator doesn't hide it.
        #expect(name("Friday/\u{0301}x") == "Friday-\u{0301}x.csv")
        #expect(name("a:\u{0301}b") == "a-\u{0301}b.csv")
        #expect(name("x\\\u{0301}y") == "x-\u{0301}y.csv")
    }

    @Test("Characters Windows refuses and control characters are dropped")
    func dropped() {
        func name(_ text: String) -> String { ExportFileName.make(text, extension: "txt", fallback: "Set") }
        #expect(name("Why? Because *this* <is> \"it\" | now") == "Why Because this is it now.txt")
        #expect(name("Tab\there\nand there\u{7}") == "Tab here and there.txt")
    }

    @Test("Spaces collapse, and dots, hyphens and spaces at the ends go, so nothing is hidden")
    func trimming() {
        func name(_ text: String) -> String { ExportFileName.make(text, extension: "m3u8", fallback: "Set") }
        #expect(name("  Late   night  ") == "Late night.m3u8")
        #expect(name(".hidden") == "hidden.m3u8")
        #expect(name("Dots...") == "Dots.m3u8")
        #expect(name("-Mix-") == "Mix.m3u8")
        #expect(name("v1.2 mix") == "v1.2 mix.m3u8", "dots inside stay")
    }

    @Test("Accents and symbols stay")
    func nonASCII() {
        #expect(ExportFileName.make("Łaszewo & Tiësto ☕", extension: "xml", fallback: "Set") == "Łaszewo & Tiësto ☕.xml")
    }

    @Test("A name with nothing left uses the fallback, then Export")
    func fallback() {
        #expect(ExportFileName.make("???", extension: "csv", fallback: "Untitled") == "Untitled.csv")
        #expect(ExportFileName.make("...", extension: "csv", fallback: "Untitled") == "Untitled.csv")
        #expect(ExportFileName.make("", extension: "csv", fallback: "") == "Export.csv")
        #expect(ExportFileName.make("***", extension: "csv", fallback: "<>") == "Export.csv")
    }

    @Test("A long name is cut by bytes, never inside a character, and what's left is tidy")
    func long() {
        let ascii = ExportFileName.make(String(repeating: "a", count: 300), extension: "csv", fallback: "Set")
        #expect(ascii == String(repeating: "a", count: ExportFileName.maxStemBytes) + ".csv")

        let wide = ExportFileName.make(String(repeating: "Ł", count: 300), extension: "csv", fallback: "Set")
        #expect(wide == String(repeating: "Ł", count: ExportFileName.maxStemBytes / 2) + ".csv", "two bytes each")

        let emoji = ExportFileName.make(String(repeating: "🔥", count: 100), extension: "csv", fallback: "Set")
        #expect(emoji == String(repeating: "🔥", count: ExportFileName.maxStemBytes / 4) + ".csv", "four bytes each")

        let space = ExportFileName.make(String(repeating: "a", count: ExportFileName.maxStemBytes - 1) + " tail", extension: "csv", fallback: "Set")
        #expect(space == String(repeating: "a", count: ExportFileName.maxStemBytes - 1) + ".csv", "a cut that ends on a space drops it")
        #expect(emoji.utf8.count <= 255 && wide.utf8.count <= 255)
    }

    @Test("A backup is named for the day, with the extension the importer reads")
    func backup() {
        let day = Fixture.utc(2026, 11, 17, 3)
        #expect(ExportFileName.backup(stem: "Starhop backup", on: day, in: .gmt) == "Starhop backup 2026-11-17.starhop.json")
        #expect(ExportFileName.backup(stem: "Starhop backup", on: day, in: TimeZone(identifier: "America/New_York")!) == "Starhop backup 2026-11-16.starhop.json")
        #expect(ExportFileName.backup(stem: "Copia de seguridad: Starhop", on: day, in: .gmt) == "Copia de seguridad - Starhop 2026-11-17.starhop.json")
        #expect(ExportFileName.backup(stem: "", on: day, in: .gmt) == "2026-11-17.starhop.json")
        #expect(StarhopBackup.fileExtension == "starhop.json")
    }
}
