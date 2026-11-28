import Foundation

/// The iPhone Duo half open on the booth's table (docs/design/booth.md, Tabletop): which Booth the hinge
/// asks for, and where its parts go. Values only: the app reads the hinge (`UIHingeInteraction`) and the
/// fold's line on the window, and lays Booth out from what this returns.
///
/// The hinge decides, never the window's size: half open between 60° and 150°, with the fold across the
/// window, is the tabletop (the upper half stands like a monitor, the lower lies flat under the hands);
/// with the fold down the window it's the book (today's two columns, split at the fold). Anything else, or
/// no hinge at all, is today's Booth.
public enum BoothFold {
    /// What the hinge says, as the app reads it from `UIHinge`.
    public struct Hinge: Sendable, Hashable {
        public enum Status: Sendable, Hashable {
            case unknown
            case closed
            case partiallyOpen
            case fullyOpen
        }

        public var status: Status
        /// The angle between the halves in degrees: 0 shut, 180 flat.
        public var degrees: Double

        public init(status: Status, degrees: Double) {
            self.status = status
            self.degrees = degrees
        }

        /// From `UIHinge.angle`, which is in radians.
        public init(status: Status, radians: Double) {
            self.init(status: status, degrees: radians * 180 / .pi)
        }
    }

    /// Where the fold runs on the window, in the window's own points: across it at `y`, or down it at `x`.
    /// The hinge interaction gives no rect of its own, so the fold is a line, and `margin` either side of it
    /// is the band nothing is drawn across.
    public enum Line: Sendable, Hashable {
        case across(y: Double)
        case down(x: Double)
    }

    public enum Posture: Sendable, Hashable {
        /// Today's Booth: closed, open flat, the hinge unknown or outside the angles, or no fold on this window.
        case flat
        /// Half open with the fold across the window. `fold` is the band left plain black.
        case tabletop(fold: MapRect)
        /// Half open with the fold down the window: the two columns split at `fold`.
        case book(fold: MapRect)

        public var isTabletop: Bool {
            if case .tabletop = self { return true }
            return false
        }
    }

    /// The angles a half-open Duo reads as a stand: under 60° it's nearly shut, past 150° nearly flat.
    public static let angles: ClosedRange<Double> = 60...150
    /// Plain black either side of the fold, so nothing sits on the hinge or is drawn across it.
    public static let margin: Double = 6
    /// How long a new posture has to hold before Booth changes for it, so a wobble doesn't flip the layout.
    public static let settle: Duration = .milliseconds(300)

    /// The Booth the hinge asks for. `line` is the fold on this window (nil when the window's screen has
    /// none); a fold that misses the window, or leaves either side too thin to hold anything, is flat.
    public static func posture(hinge: Hinge?, line: Line?, window: MapSize) -> Posture {
        guard let hinge, let line, hinge.status == .partiallyOpen, angles.contains(hinge.degrees),
              window.width > 0, window.height > 0 else { return .flat }
        switch line {
        case .across(let y):
            guard y - margin >= minimumSide, window.height - (y + margin) >= minimumSide else { return .flat }
            return .tabletop(fold: MapRect(x: 0, y: y - margin, width: window.width, height: margin * 2))
        case .down(let x):
            guard x - margin >= minimumSide, window.width - (x + margin) >= minimumSide else { return .flat }
            return .book(fold: MapRect(x: x - margin, y: 0, width: margin * 2, height: window.height))
        }
    }

    /// The thinnest a half can be and still be a half: a fold this near the window's edge isn't one Booth
    /// can split at.
    static let minimumSide: Double = 120

    /// The tabletop's parts (docs/design/booth.md, Tabletop), in the window's points.
    public struct Tabletop: Sendable, Hashable {
        /// The upper half, standing: the top bar, then Now and Up Next side by side. Read, never touched.
        public let standing: MapRect
        /// The lower half, flat under the hands.
        public let flat: MapRect
        /// Now, the leading 52% of the standing half.
        public let now: MapRect
        /// Up Next, the trailing 48%.
        public let upNext: MapRect
        /// The options, the leading 62% of the flat half, scrolling.
        public let options: MapRect
        /// Mixed In, Back and Request: the trailing 38%.
        public let controls: MapRect

        public static let nowShare = 0.52
        public static let optionsShare = 0.62

        public init(window: MapSize, fold: MapRect) {
            standing = MapRect(x: 0, y: 0, width: window.width, height: max(0, fold.minY))
            flat = MapRect(x: 0, y: fold.maxY, width: window.width, height: max(0, window.height - fold.maxY))
            let nowWidth = (standing.width * Self.nowShare).rounded()
            now = MapRect(x: 0, y: 0, width: nowWidth, height: standing.height)
            upNext = MapRect(x: nowWidth, y: 0, width: standing.width - nowWidth, height: standing.height)
            let optionsWidth = (flat.width * Self.optionsShare).rounded()
            options = MapRect(x: 0, y: flat.minY, width: optionsWidth, height: flat.height)
            controls = MapRect(x: optionsWidth, y: flat.minY, width: flat.width - optionsWidth, height: flat.height)
        }
    }

    /// The book's two columns: Now's up to the fold, the options' from it. Today's Booth splits at 55%.
    public static func bookColumns(window: MapSize, fold: MapRect) -> (leading: Double, trailing: Double) {
        (max(0, fold.minX), max(0, window.width - fold.maxX))
    }
}
