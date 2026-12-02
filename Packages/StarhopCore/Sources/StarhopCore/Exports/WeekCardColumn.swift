/// The week card's type under its map band (docs/design/week-card.md, What it shows), in the card's points: the
/// count at 420 pt, what else 26 pt under it, and the best new mix 22 pt under that (or in what else's place when
/// it's left out), its lines 22 pt apart.
///
/// The best new mix always keeps 24 pt clear above the footer's capitals, measured from the bottom of its last
/// line (its descenders). When it needs more room than that leaves (three lines under what else, the long-title
/// demo), the count and everything under it rise together, and the map band's bottom, 24 pt above the count's
/// capitals, rises with them. The title, the dates, the band's top and the footer never move (the art director's
/// gate, 2026-12-02: three lines ran to 14 pt over "Made with").
///
/// Pure maths: the app passes the type's measurements.
public struct WeekCardColumn: Sendable, Hashable {
    /// The count's baseline when the best new mix fits under it.
    public static let countBaseline = 420.0
    /// What else, under the count.
    public static let detailsGap = 26.0
    /// The best new mix's first line, under what else (or under the count, in what else's place).
    public static let bestGap = 22.0
    /// From one of the best new mix's lines to the next.
    public static let bestPitch = 22.0
    /// The most lines the best new mix takes before its type steps down.
    public static let bestLineLimit = 3
    /// The most lines it takes at its smallest type; past them it's left out whole (week-card.md, Room above the
    /// footer).
    public static let bestMostLines = 5
    /// The room kept between the best new mix's last line and the footer's capitals.
    public static let footerClearance = 24.0
    /// The room between the map band's bottom and the count's capitals.
    public static let bandGap = 24.0

    /// The count's baseline: 420 pt, or higher when the best new mix needs the room.
    public let countBaseline: Double
    /// What else's baseline, 26 pt under the count (where the best new mix starts when what else is left out).
    public let detailsBaseline: Double
    /// The best new mix's first baseline.
    public let bestBaseline: Double
    /// The best new mix's last baseline (its first, for one line; nil without one).
    public let lastBestBaseline: Double?
    /// How far the count rose to make room: 0 when the best new mix fits.
    public let lift: Double
    /// The map band's bottom: 24 pt above the count's capitals.
    public let bandBottom: Double

    /// The best new mix's type size (docs/design/week-card.md, Room above the footer), given how many lines it takes
    /// at a size (`lines`): `largest` when that's three lines or fewer, else a point smaller at a time down to
    /// `smallest`, where it stays and takes the lines it needs, up to five. Nil past five: the best-mix line is left
    /// out whole, as in a week without one, never merged into a last line that's cut.
    public static func bestSize(largest: Double, smallest: Double, lines: (Double) -> Int) -> Double? {
        var size = largest
        var count = lines(size)
        while count > bestLineLimit, size > smallest {
            size = max(smallest, size - 1)
            count = lines(size)
        }
        return count <= bestMostLines ? size : nil
    }

    /// - Parameters:
    ///   - hasDetails: whether what else shows.
    ///   - bestLines: the best new mix's lines; 0 when there isn't one.
    ///   - bestDescent: how far the best new mix's type reaches under its baseline.
    ///   - countCapHeight: the count's capitals.
    ///   - footerBaseline: "Made with"'s baseline.
    ///   - footerCapHeight: "Made with"'s capitals.
    public init(
        hasDetails: Bool, bestLines: Int, bestDescent: Double, countCapHeight: Double, footerBaseline: Double,
        footerCapHeight: Double
    ) {
        let lines = max(0, bestLines)
        let firstBest = Self.countBaseline + Self.detailsGap + (hasDetails ? Self.bestGap : 0)
        let lastBest = firstBest + Double(max(0, lines - 1)) * Self.bestPitch
        let lowest = footerBaseline - footerCapHeight - Self.footerClearance - bestDescent
        let lift = lines > 0 ? max(0, lastBest - lowest) : 0
        self.lift = lift
        countBaseline = Self.countBaseline - lift
        detailsBaseline = countBaseline + Self.detailsGap
        bestBaseline = firstBest - lift
        lastBestBaseline = lines > 0 ? lastBest - lift : nil
        bandBottom = countBaseline - countCapHeight - Self.bandGap
    }
}
