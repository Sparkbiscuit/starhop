import Foundation
import Testing
@testable import StarhopCore

@Suite("Set sheet")
struct SetSheetTests {
    typealias Fixture = ExportFixture

    @Test("The sheet, exactly: title and date, numbered songs with key and BPM, transitions and a footer")
    func golden() {
        let link = ShareCardDetails.storeLink(providerToken: "129157358", campaign: "setsheet")
        let footer = "Made with Starhop: " + link.absoluteString
        let expected = """
        Friday · 2026-11-20

        01  Glass Harbor - Night Drive  [8A · 124 BPM]
            ↳ Blend · In G♭ 🔥🔥🔥
        02  Glass Harbor - Low Tide  [10B · 126 BPM]
            ↳ Echo out
        03  Warehouse Edit

        Made with Starhop: https://apps.apple.com/app/apple-store/id6835251078?pt=129157358&ct=setsheet&mt=8

        """
        #expect(SetSheet.text(Fixture.friday(), footer: footer) == expected)
    }

    @Test("Start times go after the number when asked for")
    func times() {
        var options = SetSheet.Options()
        options.includesTimes = true
        let expected = """
        Friday · 2026-11-20

        01  0:00  Glass Harbor - Night Drive  [8A · 124 BPM]
            ↳ Blend · In G♭ 🔥🔥🔥
        02  3:21  Glass Harbor - Low Tide  [10B · 126 BPM]
            ↳ Echo out
        03  6:25  Warehouse Edit

        """
        #expect(SetSheet.text(Fixture.friday(), options: options) == expected)
    }

    @Test("Keys, BPM and transitions can each be left out, and keys can use another notation")
    func options() {
        var options = SetSheet.Options()
        options.includesKeys = false
        #expect(SetSheet.text(Fixture.friday(), options: options).contains("[124 BPM]"))
        options.includesBPM = false
        #expect(SetSheet.text(Fixture.friday(), options: options).contains("Night Drive\n"))
        options = SetSheet.Options()
        options.includesBPM = false
        #expect(SetSheet.text(Fixture.friday(), options: options).contains("[8A]"))

        options = SetSheet.Options()
        options.includesTransitions = false
        #expect(!SetSheet.text(Fixture.friday(), options: options).contains("↳"))

        options = SetSheet.Options()
        options.notation = .musical
        #expect(SetSheet.text(Fixture.friday(), options: options).contains("[Am · 124 BPM]"))
        options.notation = .openKey
        #expect(SetSheet.text(Fixture.friday(), options: options).contains("[1m · 124 BPM]"))
    }

    @Test("The date is the day it falls on in the zone given")
    func dateZone() {
        let evening = Fixture.utc(2026, 11, 20, 3)
        var options = SetSheet.Options()
        #expect(SetSheet.text(Fixture.friday(date: evening), options: options).hasPrefix("Friday · 2026-11-20\n"))
        options.timeZone = TimeZone(identifier: "America/New_York")!
        #expect(SetSheet.text(Fixture.friday(date: evening), options: options).hasPrefix("Friday · 2026-11-19\n"))
        #expect(SetSheet.text(Fixture.friday(date: nil), options: options).hasPrefix("Friday\n\n01"))
    }

    @Test("A song missing its BPM, key or both shows only what it has, never a zero")
    func missingValues() {
        let noBPM = Song(id: "a", title: "One", artist: "A", key: Fixture.resolved(Fixture.aMinor), addedAt: Fixture.added)
        let noKey = Song(id: "b", title: "Two", artist: "B", bpm: Fixture.resolved(100), addedAt: Fixture.added)
        let neither = Song(id: "c", title: "Three", artist: "C", bpm: Fixture.resolved(0), addedAt: Fixture.added)
        let expected = """
        Mix

        01  A - One  [8A]
        02  B - Two  [100 BPM]
        03  C - Three

        """
        #expect(SetSheet.text(Fixture.plain([noBPM, noKey, neither], name: "Mix")) == expected)
    }

    @Test("A transition says only what it has: flames alone, notes alone, or nothing at all")
    func transitionLines() {
        let a = Song(id: "a", title: "One", artist: "A", addedAt: Fixture.added)
        let b = Song(id: "b", title: "Two", artist: "B", addedAt: Fixture.added)
        let c = Song(id: "c", title: "Three", artist: "C", addedAt: Fixture.added)
        let d = Song(id: "d", title: "Four", artist: "D", addedAt: Fixture.added)
        let transitions = [
            Transition(from: "a", to: "b", rating: 5, createdAt: Fixture.added),
            Transition(from: "b", to: "c", notes: "Wait for the vocal", createdAt: Fixture.added),
            Transition(from: "c", to: "d", createdAt: Fixture.added),
        ]
        let set = ExportedSet(
            setlist: Fixture.setlist("Mix", date: nil, songs: [a, b, c, d]), songs: [a, b, c, d],
            transitions: transitions, untitledName: "Untitled"
        )
        let expected = """
        Mix

        01  A - One
            ↳ 🔥🔥🔥🔥🔥
        02  B - Two
            ↳ Wait for the vocal
        03  C - Three
        04  D - Four

        """
        #expect(SetSheet.text(set) == expected, "a saved transition with nothing to say adds no line")
    }

    @Test("Line breaks in notes and names don't break the layout")
    func lineBreaks() {
        let a = Song(id: "a", title: "One\nEdit", artist: "A", addedAt: Fixture.added)
        let b = Song(id: "b", title: "Two", artist: "B", addedAt: Fixture.added)
        let transition = Transition(from: "a", to: "b", technique: .loop, notes: "Line one\n\nline  two ", createdAt: Fixture.added)
        let set = ExportedSet(
            setlist: Fixture.setlist("Late\nnight", date: nil, songs: [a, b]), songs: [a, b],
            transitions: [transition], untitledName: "Untitled"
        )
        #expect(SetSheet.text(set) == "Late night\n\n01  A - One Edit\n    ↳ Loop · Line one line two\n02  B - Two\n")
    }

    @Test("Names keep their accents and symbols")
    func nonASCII() {
        let a = Song(id: "a", title: "Łaszewo", artist: "Tiësto & Friends", addedAt: Fixture.added)
        let expected = "Wieczór\n\n01  Tiësto & Friends - Łaszewo\n"
        #expect(SetSheet.text(Fixture.plain([a], name: "Wieczór")) == expected)
    }

    @Test("The words for techniques are the app's to give, and fall back to the web's")
    func labels() {
        var options = SetSheet.Options()
        options.techniqueLabels = [.blend: "Überblendung"]
        let text = SetSheet.text(Fixture.friday(), options: options)
        #expect(text.contains("↳ Überblendung · In G♭"))
        #expect(text.contains("↳ Echo out"), "a technique with no label given reads as the web's")
        #expect(SetSheet.englishTechniqueLabels.count == Technique.allCases.count)
    }

    @Test("A song with no artist has no stray dash, and a set past 99 songs keeps three digits")
    func numbering() {
        let songs = (1...100).map { Song(id: "s\($0)", title: "T\($0)", artist: $0 == 100 ? "" : "A", addedAt: Fixture.added) }
        let lines = SetSheet.text(Fixture.plain(songs)).split(separator: "\n", omittingEmptySubsequences: false)
        #expect(lines[2] == "01  A - T1")
        #expect(lines[101] == "100  T100")
    }

    @Test("An empty set is its title and a line break")
    func empty() {
        #expect(SetSheet.text(Fixture.plain([], name: "Nothing yet")) == "Nothing yet\n")
        #expect(SetSheet.text(Fixture.friday(name: "")).hasPrefix("Untitled · 2026-11-20\n"))
    }

    @Test("A chain reads like a set")
    func chain() {
        let chain = Fixture.friday(name: "Warm up", kind: .chain, date: nil)
        let text = SetSheet.text(chain)
        #expect(text.hasPrefix("Warm up\n\n01  Glass Harbor - Night Drive  [8A · 124 BPM]\n    ↳ Blend · In G♭ 🔥🔥🔥\n"))
        #expect(text.hasSuffix("03  Warehouse Edit\n"))
    }
}
