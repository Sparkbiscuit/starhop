import Testing
import StarhopCore

/// A name on a card's still sky (docs/design/pair-card.md, When a name won't fit; whole-names.md, rule 2): three lines
/// of 120 pt, a word wider than its line at 85% and then broken between its characters, never "…"; past three lines,
/// unnamed on the path and week cards and as many lines as it takes on the pair card. The type is about 6 pt a
/// character at 11 pt, as the card measures it, with the point to spare the map adds.
@Suite("A card's names")
struct CardNameTests {
    static func measure(_ text: String, _ scale: Double) -> Double {
        Double(text.count) * 6 * scale + 1
    }

    /// The gate's titles (pair-card.md, The gate).
    static let remix44 = "Riverbank Strobe (Tide Index Extended Remix)"
    static let remix50 = "Harbour Lights After Dark (Saltmarsh Extended Mix)"
    static let word20 = "Superstratospherical"
    static let title70 = "The Long Way Round to Morning (Kiln Session Extended Version) Live Cut"

    @Test func theGateTitlesAreTheLengthsTheGateNames() {
        #expect(Self.remix44.count == 44)
        #expect(Self.remix50.count == 50)
        #expect(Self.word20.count == 20)
        #expect(Self.title70.count == 70)
    }

    @Test("One or two lines set as the live map sets them")
    func oneAndTwoLinesAsTheMap() throws {
        for title in ["Glasshouse", "Afterparty Rules", "Aa Bb Cc Dd Ee", "Tidewater (Extended Mix)"] {
            let map = try #require(NetworkLabels.lines(title, width: 120) { Self.measure($0, 1) })
            let card = try #require(NetworkLabels.cardLines(title, width: 120, measure: Self.measure))
            #expect(card.lines == map.lines, "\(title)")
            #expect(card.width == map.width)
            #expect(card.scale == 1)
        }
    }

    @Test("Three lines at 1x hold a 44-character remix, the lines as even as they go")
    func threeLines() throws {
        let set = try #require(NetworkLabels.cardLines(Self.remix44, width: 120, measure: Self.measure))
        #expect(set.lines.count == 3)
        #expect(set.scale == 1)
        #expect(set.lines.joined(separator: " ") == Self.remix44)
        #expect(set.lines.allSatisfy { Self.measure($0, 1) <= 120 })
        #expect(set.width == set.lines.map { Self.measure($0, 1) }.max())
        // Balanced: no line runs much longer than the others.
        let widths = set.lines.map { Self.measure($0, 1) }
        #expect(widths.max()! - widths.min()! <= 40)
    }

    @Test("Past three lines a path or week card leaves the name out; the pair card takes the lines it needs")
    func pastThreeLines() throws {
        #expect(NetworkLabels.cardLines(Self.title70, width: 120, measure: Self.measure) == nil)
        let pair = try #require(NetworkLabels.cardLines(Self.title70, width: 120, limit: nil, measure: Self.measure))
        #expect(pair.lines.count == 4)
        #expect(pair.scale == 1)
        #expect(pair.lines.joined(separator: " ") == Self.title70)
        #expect(pair.lines.allSatisfy { Self.measure($0, 1) <= 120 })
    }

    @Test("A word wider than its line shrinks to 85%, with the rest of the name")
    func longWordShrinks() throws {
        // 20 characters: 121 pt at 1x, 103 at 85%.
        let set = try #require(NetworkLabels.cardLines(Self.word20, width: 120, measure: Self.measure))
        #expect(set.lines == [Self.word20])
        #expect(set.scale == NetworkLabels.cardWordScale)
        #expect(set.width == Self.measure(Self.word20, NetworkLabels.cardWordScale))
        let named = try #require(NetworkLabels.cardLines("Supercalifragilistic Dub", width: 120, measure: Self.measure))
        #expect(named.scale == NetworkLabels.cardWordScale)
        #expect(named.lines == ["Supercalifragilistic Dub"] || named.lines == ["Supercalifragilistic", "Dub"])
        // The live map still leaves it out.
        #expect(NetworkLabels.lines(Self.word20, width: 120) { Self.measure($0, 1) } == nil)
    }

    @Test("A word wider than its line even at 85% breaks between its characters, on lines of its own")
    func longWordBreaks() throws {
        let word = String(repeating: "Abcdefghij", count: 3)
        let set = try #require(NetworkLabels.cardLines("Dub " + word + " Mix", width: 120, measure: Self.measure))
        #expect(set.scale == NetworkLabels.cardWordScale)
        #expect(set.lines.count <= 3)
        #expect(set.lines.first == "Dub")
        #expect(set.lines.joined().filter { $0 != " " } == "Dub" + word + "Mix")
        #expect(set.lines.allSatisfy { Self.measure($0, NetworkLabels.cardWordScale) <= 120 })
        // The word starts a line, and its pieces run as even as they go: no stub of a letter or two.
        let pieces = set.lines.dropFirst()
        #expect(pieces.allSatisfy { $0.count >= 8 })
    }

    @Test("A word too long for three lines even broken: out on a path card, whole on the pair card")
    func veryLongWord() throws {
        let word = String(repeating: "Abcdefghij", count: 8)
        #expect(NetworkLabels.cardLines(word, width: 120, measure: Self.measure) == nil)
        let pair = try #require(NetworkLabels.cardLines(word, width: 120, limit: nil, measure: Self.measure))
        #expect(pair.lines.joined() == word)
        #expect(pair.lines.count == 4)
    }

    @Test("No break at a no-break space, here as on the map")
    func noBreakSpace() throws {
        let set = try #require(NetworkLabels.cardLines("Kopf\u{00A0}hoch und los", width: 60, measure: Self.measure))
        #expect(set.lines.contains("Kopf\u{00A0}hoch") || set.lines.contains { $0.hasPrefix("Kopf\u{00A0}hoch") })
    }

    @Test("Never an ellipsis, whatever the title")
    func neverAnEllipsis() {
        for title in [Self.remix44, Self.remix50, Self.word20, Self.title70, String(repeating: "x", count: 200)] {
            for limit in [NetworkLabels.cardLineLimit, nil] {
                guard let set = NetworkLabels.cardLines(title, width: 120, limit: limit, measure: Self.measure) else { continue }
                #expect(!set.lines.joined().contains("…"))
                #expect(set.lines.joined().filter { $0 != " " } == title.filter { $0 != " " })
            }
        }
    }
}

/// The camera makes room for a tall name over or under its star (pair-card.md, When a name won't fit): the stars
/// keep its reach from the band's ends, less the 12 pt it may take past the band.
@Suite("A card's camera and its tall names")
struct CardCameraReachTests {
    static let band = MapRect(x: 0, y: 124, width: 360, height: 224)
    static let margin = 22.0

    /// A pair one above the other, 200 layout units apart, at the sky's usual zoom of 1.
    static func pair(reach: Double, width: Double = 100) -> [CardCamera.Name] {
        [
            CardCamera.Name(star: MapPoint(x: 0, y: 0), width: width, reach: reach),
            CardCamera.Name(star: MapPoint(x: 40, y: 200), width: width, reach: reach),
        ]
    }

    static func frame(_ names: [CardCamera.Name], namesKeepSize: Bool) -> CardCamera.Framing {
        let xs = names.map(\.star.x), ys = names.map(\.star.y)
        let box = MapRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        return CardCamera.frame(
            box: box, usual: 1, names: names, band: band, margin: margin, zoomsOutFreely: true,
            namesKeepSize: namesKeepSize
        )
    }

    /// The top star's name over it and the bottom star's under it, as drawn at `framing`, stay inside the band and the
    /// 12 pt past it.
    static func namesFit(_ names: [CardCamera.Name], _ framing: CardCamera.Framing) -> Bool {
        let ys = names.map { band.midY + framing.scale * ($0.star.y - framing.center.y) }
        let drawn = framing.scale * framing.nameScale
        let slack = 1e-6
        return ys[0] - names[0].reach * drawn >= band.minY - CardCamera.nameSpill - slack
            && ys[1] + names[1].reach * drawn <= band.maxY + CardCamera.nameSpill + slack
    }

    @Test("One or two lines (no reach) frame as before")
    func noReachAsBefore() {
        let plain = Self.frame(Self.pair(reach: 0), namesKeepSize: true)
        // 224 less 24 at each end, over 200 units.
        #expect(abs(plain.scale - 176.0 / 200) < 1e-12)
    }

    @Test("A three-line name's reach zooms the pair out until it fits over the top star and under the bottom one")
    func tallNamesZoomOut() {
        for keep in [false, true] {
            let names = Self.pair(reach: 48)
            let framing = Self.frame(names, namesKeepSize: keep)
            let plain = Self.frame(Self.pair(reach: 0), namesKeepSize: keep)
            #expect(framing.scale < plain.scale)
            #expect(Self.namesFit(names, framing), "names keep size: \(keep)")
        }
    }

    @Test("A pair card's five-line names keep 1x and still fit")
    func fiveLinesAtOneX() {
        let names = Self.pair(reach: 5 * 13.1 + 5 + 4)
        let framing = Self.frame(names, namesKeepSize: true)
        #expect(framing.scale < 1)
        #expect(abs(framing.scale * framing.nameScale - 1) < 1e-12)
        #expect(Self.namesFit(names, framing))
    }
}
