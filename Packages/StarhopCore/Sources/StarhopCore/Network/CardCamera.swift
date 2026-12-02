/// A card's camera (docs/design/share-card.md and pair-card.md, The map band): the zoom that frames a card's lit
/// stars, and the names it shows, into its map band, and the point that goes in the band's middle. Pure maths:
/// the stars are in layout units, `usual` is the sky's usual zoom for them (a star at layout x sits at x × usual
/// in the camera's units at zoom 1), and the band and the names are in card points. The card draws the chart at
/// the returned scale, so at scale k two stars a layout unit apart sit k × usual points apart on the card.
public enum CardCamera {
    /// The closest a card zooms: a near pair or a short path stops here, in the band's middle.
    public static let maximumScale = 1.2
    /// The farthest a card zooms out unless it zooms out freely (the share card's path).
    public static let minimumScale = 0.65
    /// The farthest any card zooms out, even one that zooms out freely: never 0, which a band with no room asked for
    /// (a set's name long enough to take the whole band, the 1.1 code review) and the still sky divides by.
    public static let smallestScale = 0.05
    /// The lit stars sit this far in from the band's sides,
    public static let sideInset = 30.0
    /// and this far from its top and bottom, so a name above or below its star stays inside the band (the art
    /// director's gate, 2026-12-01: with no inset a tall path's lowest name sat 3 pt above the list).
    public static let endInset = 24.0

    /// The band to frame a card that draws no names into (the share card's set): `band` grown by `endInset` at
    /// its top and bottom, so `frame` puts the stars across the band's whole height. The ends keep room for names
    /// over and under the stars, and a card with none keeps none: the 1.1 gate (2026-12-02) found the set's
    /// constellation at about 70% of its size at the 1.0.1 gate, 314 x 368 px against 438 x 524, since the
    /// ends had come in for the paths' names. The shared sheet's sky keeps them: it fades over its last 24 pt.
    public static func namelessBand(_ band: MapRect) -> MapRect {
        MapRect(x: band.minX, y: band.minY - endInset, width: band.width, height: band.height + 2 * endInset)
    }

    /// A star's place for a card's share link (`SharedSelection.Song.place`): its point on the card, 0 to 1 across
    /// and down `framed`, the band the camera framed the stars into (`namelessBand` for a set, the map band for a
    /// path), whose height over width is the link's aspect. Taken against that band the stars sit 30 pt from its
    /// sides and 24 pt from its ends, as every link's places do (`SharedSelection.layoutPlaces`); against a set's
    /// map band its top and bottom stars would sit on 0 and 1, and any past them would be cut to the edge. Nil
    /// for a band with no area.
    public static func linkPlace(_ point: MapPoint, in framed: MapRect) -> MapPoint? {
        guard framed.width > 0, framed.height > 0 else { return nil }
        return MapPoint(x: (point.x - framed.minX) / framed.width, y: (point.y - framed.minY) / framed.height)
    }

    /// How far a name may reach past the band's top or bottom, into the 24 pt between the band and the type over and
    /// under it (the question and the verdict, the title and the list): half of it, so a name never crosses the type.
    public static let nameSpill = 12.0

    /// A named star: where it is, and how wide its name is drawn at 1x. A name sits centred under or over its star.
    public struct Name: Sendable, Hashable {
        /// The star, in layout units.
        public var star: MapPoint
        /// The name's width at 1x, in points.
        public var width: Double
        /// How far the name reaches over or under its star at 1x, in points: its height, the gap and the star's core.
        /// 0 leaves the stars' 24 pt from the band's ends as all the room a name needs, as for one or two lines.
        public var reach: Double

        public init(star: MapPoint, width: Double, reach: Double = 0) {
            self.star = star
            self.width = width
            self.reach = reach
        }
    }

    public struct Framing: Sendable, Hashable {
        /// The picture's scale: the card's zoom over the sky's usual one.
        public let scale: Double
        /// The layout point that goes in the band's middle.
        public let center: MapPoint
        /// How much larger than the chart's zoom the names are drawn, in the chart's own units: 1, or 1 ÷ `scale`
        /// for names that keep their 1x size on a card zoomed out past 1x.
        public let nameScale: Double

        public init(scale: Double, center: MapPoint, nameScale: Double) {
            self.scale = scale
            self.center = center
            self.nameScale = nameScale
        }
    }

    /// Frames the stars inside `box` (their bounds, in layout units) into `band`, 30 pt in from its sides and 24 pt
    /// from its top and bottom, with the `names` between the card's `margin`s and centred there: no closer than
    /// `maximumScale`, and no farther out than `minimumScale` unless the card `zoomsOutFreely`.
    ///
    /// With `namesKeepSize` (the pair card, the week card) the names are never drawn smaller than at 1x, whatever the
    /// zoom: they're the card's subject, and at a far pair's zoom they'd go unreadable. A card that has to zoom out
    /// past 1x draws them at their 1x size, and zooms out until they fit between the margins at that size. At 1x and
    /// closer it frames as any card does.
    public static func frame(
        box: MapRect, usual: Double, names: [Name], band: MapRect, margin: Double, zoomsOutFreely: Bool,
        namesKeepSize: Bool = false
    ) -> Framing {
        let room = MapSize(width: band.width - 2 * sideInset, height: band.height - 2 * endInset)
        let lineWidth = band.width - 2 * margin
        var horizontal = box.width > 0 ? room.width / (box.width * usual) : maximumScale
        // A path's names sit centred under or over their stars and are always drawn, so the names, not only the
        // stars, have to fit inside the card's margins: a long name on an end star ran off the card's edge (the
        // Nick pass, 2026-12-01). Names scale with the card here, so the fit is on the names' extent too, and the
        // camera centres that extent. In the camera's units at zoom 1: a star at x × usual, its name w wide. Stars
        // framed without names (the week card's sky) hold their place in the extent too.
        var midX = box.midX
        if !names.isEmpty {
            var extents = names.map { name -> (Double, Double) in
                let half = name.width / 2
                return (name.star.x * usual - half, name.star.x * usual + half)
            }
            extents.append((box.minX * usual, box.maxX * usual))
            let left = extents.map(\.0).min() ?? 0
            let right = extents.map(\.1).max() ?? 0
            if right > left {
                horizontal = min(horizontal, lineWidth / (right - left))
                midX = (left + right) / 2 / usual
            }
        }
        var vertical = box.height > 0 ? room.height / (box.height * usual) : maximumScale
        // A name of three lines or more (pair-card.md, When a name won't fit) reaches past the 24 pt the stars keep from
        // the band's ends. It may go over its star or under it, so the stars keep its reach from both ends, less the
        // `nameSpill` it may take past the band. Names scale with the card here: at scale k the stars span
        // k × the box and a name reaches k × its reach.
        let reach = names.map(\.reach).max() ?? 0
        if reach > 0 {
            vertical = min(vertical, (band.height + 2 * nameSpill) / (box.height * usual + 2 * reach))
        }
        let floor = zoomsOutFreely ? smallestScale : minimumScale
        let scale = min(maximumScale, max(floor, min(horizontal, vertical)))
        guard namesKeepSize, scale < 1, !names.isEmpty else {
            return Framing(scale: scale, center: MapPoint(x: midX, y: box.midY), nameScale: 1)
        }
        // Below 1x the names hold their size while the stars close in, so a name no longer scales with the gap
        // between stars: at scale k a star at p sits at k × p, its name from k × p − w/2 to k × p + w/2.
        let spans: [(p: Double, half: Double)] = names.map { (p: $0.star.x * usual, half: $0.width / 2) }
            + [(p: box.minX * usual, half: 0), (p: box.maxX * usual, half: 0)]
        var k = scale
        for a in spans {
            for b in spans where a.p > b.p {
                k = min(k, (lineWidth - a.half - b.half) / (a.p - b.p))
            }
        }
        // A tall name keeps its 1x reach too, so the stars close in until it has that room at both ends.
        if reach > 0, box.height > 0 {
            let ends = max(endInset, reach - nameSpill)
            let fits = (band.height - 2 * ends) / (box.height * usual)
            if fits > 0 { k = min(k, fits) }
        }
        k = max(floor, max(smallestScale, k))
        let left = spans.map { k * $0.p - $0.half }.min() ?? 0
        let right = spans.map { k * $0.p + $0.half }.max() ?? 0
        return Framing(
            scale: k, center: MapPoint(x: (left + right) / 2 / k / usual, y: box.midY), nameScale: 1 / k
        )
    }
}
