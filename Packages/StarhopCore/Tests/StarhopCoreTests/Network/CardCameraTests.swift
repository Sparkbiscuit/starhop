import Testing
import StarhopCore

/// A card's camera (docs/design/share-card.md and pair-card.md, The map band). The pairs are the demo store's, as
/// `-StarhopPairCard` frames them on starhop-phone (2026-12-01): each star's layout position and its name's width
/// at 1x, first song first, and the sky's usual zoom for the two. Every one of these questions takes two lines, so
/// the band runs from 152 pt to 24 pt above the verdict's cap top.
@Suite("A card's camera")
struct CardCameraTests {
    struct Pair: CustomTestStringConvertible, Sendable {
        let title: String
        let usual: Double
        let names: [CardCamera.Name]

        var testDescription: String { title }

        var box: MapRect {
            let xs = names.map(\.star.x), ys = names.map(\.star.y)
            return MapRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
        }

        init(_ title: String, usual: Double, _ a: (Double, Double, Double), _ b: (Double, Double, Double)) {
            self.title = title
            self.usual = usual
            names = [a, b].map { CardCamera.Name(star: MapPoint(x: $0.0, y: $0.1), width: $0.2) }
        }
    }

    static let band = MapRect(x: 0, y: 152, width: 360, height: 220.0439)
    static let margin = 22.0

    /// Far pairs the art director's gate caught running out of the band at the share card's 0.65x floor (2026-12-01):
    /// "Holiday Mode" on "Hard", "Parking Lot Prom" on "Needs a trick".
    static let farPairs = [
        Pair("Bis die Sonne kommt into Satellite Hearts", usual: 0.911782,
             (60.260352, -395.470096, 114), (-97.259153, 124.390856, 84)),
        Pair("Copper Sun into Holiday Mode", usual: 0.635391,
             (352.563762, -128.603638, 65), (12.615730, 491.864854, 75)),
        Pair("Parking Lot Prom into Saltwater Radio", usual: 1.5,
             (-227.947759, 196.347595, 93), (-137.796427, -104.438150, 86)),
    ]

    static let glasshouse = Pair(
        "Glasshouse into Low Orbit", usual: 1.5, (251.455822, 81.316023, 64), (122.762638, 91.308500, 53)
    )
    static let tidewater = Pair(
        "Tidewater into Night Ferry", usual: 1.328215, (355.994804, 27.359330, 55), (193.370538, 182.826336, 62)
    )

    private static func frame(_ pair: Pair, band: MapRect = Self.band, pairCard: Bool = true) -> CardCamera.Framing {
        CardCamera.frame(
            box: pair.box, usual: pair.usual, names: pair.names, band: band, margin: margin,
            zoomsOutFreely: pairCard, namesKeepSize: pairCard
        )
    }

    /// Whether, at `framing`, the stars sit 30 pt in from the band's sides and 24 pt from its top and bottom, and
    /// the names, as drawn (`nameScale` times the card's zoom), between the card's margins.
    private static func fits(_ pair: Pair, _ framing: CardCamera.Framing, band: MapRect = Self.band) -> Bool {
        let slack = 1e-9
        return pair.names.allSatisfy { name in
            let x = band.midX + framing.scale * pair.usual * (name.star.x - framing.center.x)
            let y = band.midY + framing.scale * pair.usual * (name.star.y - framing.center.y)
            let half = name.width * framing.scale * framing.nameScale / 2
            return x >= band.minX + 30 - slack && x <= band.maxX - 30 + slack
                && y >= band.minY + 24 - slack && y <= band.maxY - 24 + slack
                && x - half >= band.minX + margin - slack && x + half <= band.maxX - margin + slack
        }
    }

    /// Whether the stars' spread and the names' extent, the names at 1x, still fit the band at `scale`, wherever
    /// the camera puts them.
    private static func spansFit(_ pair: Pair, scale: Double) -> Bool {
        let xs = pair.names.map { scale * pair.usual * $0.star.x }
        let left = zip(xs, pair.names).map { $0 - $1.width / 2 }.min()!
        let right = zip(xs, pair.names).map { $0 + $1.width / 2 }.max()!
        return scale * pair.usual * pair.box.width <= band.width - 60
            && scale * pair.usual * pair.box.height <= band.height - 48
            && right - left <= band.width - 2 * margin
    }

    @Test("At the share card's 0.65x floor a far pair's stars run out of the band", arguments: farPairs)
    func floorOverflows(_ pair: Pair) {
        let framing = Self.frame(pair, pairCard: false)
        #expect(framing.scale == CardCamera.minimumScale)
        #expect(framing.nameScale == 1)
        #expect(!Self.fits(pair, framing))
    }

    @Test("The pair card zooms a far pair out until both stars and both names, at 1x, sit inside the band", arguments: farPairs)
    func farPairFits(_ pair: Pair) {
        let framing = Self.frame(pair)
        #expect(framing.scale < CardCamera.minimumScale)
        // The names are drawn at 1 ÷ the zoom in the chart's units: 11 pt on the card.
        #expect(abs(framing.scale * framing.nameScale - 1) < 1e-12)
        #expect(Self.fits(pair, framing))
        // And no farther out than it takes.
        #expect(Self.spansFit(pair, scale: framing.scale))
        #expect(!Self.spansFit(pair, scale: framing.scale * 1.001))
    }

    @Test("A near pair frames as before: 1.2x, its names zooming with it")
    func nearPair() {
        let pair = Self.glasshouse
        let framing = Self.frame(pair)
        #expect(framing.scale == CardCamera.maximumScale)
        #expect(framing.nameScale == 1)
        #expect(framing == Self.frame(pair, pairCard: false))
        #expect(Self.fits(pair, framing))
    }

    @Test("A far pair fits the band below the last baseline of each question")
    func differentQuestionHeights() {
        let pair = Self.farPairs[0]
        // The last baselines for one, two and three lines sit at 100, 128 and 156 pt. The verdict sets a common foot.
        let bands = [124.0, 152.0, 180.0].map { top in
            MapRect(x: 0, y: top, width: Self.band.width, height: Self.band.maxY - top)
        }
        let frames = bands.map { Self.frame(pair, band: $0) }
        for (band, frame) in zip(bands, frames) {
            #expect(Self.fits(pair, frame, band: band))
            #expect(abs(frame.scale * frame.nameScale - 1) < 1e-12)
        }
        #expect(frames[0].scale > frames[1].scale)
        #expect(frames[1].scale > frames[2].scale)
    }

    @Test("A pair its stars hold between 0.65x and 1x keeps its zoom; only its names come up to 1x")
    func namesComeUpToOneX() {
        let pair = Self.tidewater
        let framing = Self.frame(pair)
        let before = Self.frame(pair, pairCard: false)
        #expect(before.scale > CardCamera.minimumScale && before.scale < 1)
        #expect(framing.scale == before.scale)
        #expect(abs(framing.nameScale - 1 / framing.scale) < 1e-12)
        #expect(Self.fits(pair, framing))
    }

    @Test("Without names it frames the stars alone, between the floor and 1.2x")
    func noNames() {
        let pair = Self.farPairs[2]
        let framing = CardCamera.frame(
            box: pair.box, usual: pair.usual, names: [], band: Self.band, margin: Self.margin, zoomsOutFreely: true,
            namesKeepSize: true
        )
        #expect(framing.nameScale == 1)
        #expect(framing.center == pair.box.center)
        #expect(abs(framing.scale * pair.usual * pair.box.height - (Self.band.height - 48)) < 1e-9)
    }

    /// The share card's set (12 songs, so 15 pt rows): its band runs from 146 pt to 313 pt, 24 pt under the summary
    /// and over the first row's cap top. Friday at Kiln's stars, as the demo store lays them out: taller than wide.
    static let setBand = MapRect(x: 0, y: 146, width: 360, height: 166.6)
    static let setBox = MapRect(x: -120, y: -150, width: 200, height: 260)

    @Test("A set draws no names, so its stars take the band's whole height; a path's keep 24 pt for theirs")
    func namelessCardKeepsNoRoomForNames() {
        // Zoomed out under 1.2x, as the set's is (about 0.46x on the demo store).
        let usual = 1.0
        func litHeight(_ band: MapRect) -> Double {
            let framing = CardCamera.frame(
                box: Self.setBox, usual: usual, names: [], band: band, margin: Self.margin, zoomsOutFreely: true
            )
            return Self.setBox.height * usual * framing.scale
        }
        // As at the 1.0.1 gate: 167 pt, 501 px at 3x.
        #expect(abs(litHeight(CardCamera.namelessBand(Self.setBand)) - Self.setBand.height) < 0.001)
        // With the ends kept, as a path keeps them for its names: 119 pt, the 70% the 1.1 gate caught on the set.
        #expect(abs(litHeight(Self.setBand) - (Self.setBand.height - 2 * CardCamera.endInset)) < 0.001)
        // The band's middle doesn't move: the camera centres the stars on the same line either way.
        #expect(CardCamera.namelessBand(Self.setBand).midY == Self.setBand.midY)
    }

    @Test("A set's link places are on the band its stars were framed into: 24 pt in from its ends, at the card's shape")
    func setLinkPlaces() throws {
        let usual = 1.0
        let framed = CardCamera.namelessBand(Self.setBand)
        let framing = CardCamera.frame(
            box: Self.setBox, usual: usual, names: [], band: framed, margin: Self.margin, zoomsOutFreely: true
        )
        // The box's top-left and bottom-right stars where the card draws them: the framing's centre in the band's
        // middle, scale × usual points to a layout unit.
        let k = framing.scale * usual
        let onCard = [
            MapPoint(x: Self.setBox.minX, y: Self.setBox.minY), MapPoint(x: Self.setBox.maxX, y: Self.setBox.maxY),
        ].map { MapPoint(x: framed.midX + ($0.x - framing.center.x) * k, y: framed.midY + ($0.y - framing.center.y) * k) }
        let places = try onCard.map { try #require(CardCamera.linkPlace($0, in: framed)) }
        // The top and bottom stars sit 24 pt in from the ends, as every link's places do. Against the card's map band
        // they'd sit on 0 and 1, the band's edges.
        #expect(abs(places[0].y - CardCamera.endInset / framed.height) < 1e-9)
        #expect(abs(places[1].y - (1 - CardCamera.endInset / framed.height)) < 1e-9)
        #expect(places.allSatisfy { (0...1).contains($0.x) })
        #expect(abs(try #require(CardCamera.linkPlace(onCard[0], in: Self.setBand)).y) < 1e-9)
        // Drawn in a band of the link's aspect, as the shared sheet and page draw them, the places keep the card's shape.
        let aspect = framed.height / framed.width
        let placedSlope = (places[1].y - places[0].y) * aspect / (places[1].x - places[0].x)
        let drawnSlope = (onCard[1].y - onCard[0].y) / (onCard[1].x - onCard[0].x)
        #expect(abs(placedSlope - drawnSlope) < 1e-9)
        #expect(CardCamera.linkPlace(onCard[0], in: MapRect(x: 0, y: 0, width: 0, height: 100)) == nil)
    }

    /// A band with no room (a set's name of seven lines took the share card's band to nothing, the 1.1 code review)
    /// still frames at a scale above 0: the still sky divides by it.
    @Test func aBandWithNoRoomFramesAboveZero() {
        for height in [0.0, -1, -40] {
            let band = MapRect(x: 0, y: 314, width: 360, height: height)
            let framing = CardCamera.frame(
                box: Self.setBox, usual: 1, names: [], band: CardCamera.namelessBand(band), margin: Self.margin,
                zoomsOutFreely: true
            )
            #expect(framing.scale == CardCamera.smallestScale, "a band \(height) pt tall")
        }
        // A band with room frames as it did: far above the smallest scale.
        let framing = CardCamera.frame(
            box: Self.setBox, usual: 1, names: [], band: CardCamera.namelessBand(Self.setBand), margin: Self.margin,
            zoomsOutFreely: true
        )
        #expect(abs(framing.scale - Self.setBand.height / Self.setBox.height) < 1e-9)
    }
}
