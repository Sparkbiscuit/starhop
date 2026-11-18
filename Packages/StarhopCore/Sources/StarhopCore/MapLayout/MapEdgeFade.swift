/// The edges of the visible map where the edge fade is on.
public struct MapFadeEdges: Sendable, Hashable {
    public var leading: Bool
    public var trailing: Bool
    public var bottom: Bool

    public init(leading: Bool = false, trailing: Bool = false, bottom: Bool = false) {
        self.leading = leading
        self.trailing = trailing
        self.bottom = bottom
    }

    public static let none = MapFadeEdges()

    /// On wherever either is.
    public func union(_ other: MapFadeEdges) -> MapFadeEdges {
        MapFadeEdges(leading: leading || other.leading, trailing: trailing || other.trailing, bottom: bottom || other.bottom)
    }
}

/// Where the edge fade is on, and which empty sides' add slots show (docs/design/m1-screens.md, the edge
/// fade and Empty side; art director, M1 re-gate). Pure geometry on the canvas, in its points with the
/// origin at the top left.
///
/// - **The fade** is on at an edge only while the tree (its cards and "N more" slots) runs on past it: a
///   tree that fits is crisp with no fade, and one that doesn't trails off only where it continues. The top
///   has the toolbar's own scroll edge effect, so it's never faded here.
/// - **An add slot** is a button, and part of one reads as broken: it shows only while all of it is inside
///   the visible map and clear of the fade where the fade is on. Otherwise it fades out, and back in when a
///   pan brings it whole into view. The slots aren't part of the tree the fade looks at, so a slot hidden
///   past an edge never turns the fade on there.
public enum MapEdgeFade {
    /// How far past an edge the tree must reach to count as running on: rounding, not content.
    public static let tolerance = 0.5

    /// The map on the canvas.
    public struct Frame: Sendable, Hashable {
        /// Where the fade's edges sit: leading and trailing at the visible map's sides (on iPad and the Mac
        /// the camera's rect, past the sidebar and the inspector; on iPhone the screen's edges), the bottom
        /// at the canvas's bottom. Its top is the canvas's top.
        public var fade: MapRect
        /// The part of the canvas the bars leave uncovered, which the camera frames in.
        public var visible: MapRect
        /// The fade's full width: 24 on iPhone, 40 on iPad and the Mac (`MapDevice.edgeFade`).
        public var width: Double

        public init(fade: MapRect, visible: MapRect, width: Double) {
            self.fade = fade
            self.visible = visible
            self.width = width
        }
    }

    /// What the canvas shows for one camera position.
    public struct State: Sendable, Hashable {
        public var fades: MapFadeEdges
        /// The empty sides (`MapLayout.EmptySlot.id`) whose add slot is hidden, and the ghost cards
        /// (`MapLayout.Suggestion.id`) that are.
        public var hiddenEmpties: Set<String>

        public init(fades: MapFadeEdges = .none, hiddenEmpties: Set<String> = []) {
            self.fades = fades
            self.hiddenEmpties = hiddenEmpties
        }
    }

    /// The edges of `fade` that `tree` runs on past.
    public static func edges(tree: MapRect, fade: MapRect) -> MapFadeEdges {
        MapFadeEdges(
            leading: tree.minX < fade.minX - tolerance,
            trailing: tree.maxX > fade.maxX + tolerance,
            bottom: tree.maxY > fade.maxY + tolerance
        )
    }

    /// Whether an add slot at `slot` shows: all of it inside the visible map, and clear of the fade at each
    /// edge where `fades` has it on.
    public static func showsWhole(_ slot: MapRect, in frame: Frame, fades: MapFadeEdges) -> Bool {
        let minX = max(frame.visible.minX, frame.fade.minX + (fades.leading ? frame.width : 0))
        let maxX = min(frame.visible.maxX, frame.fade.maxX - (fades.trailing ? frame.width : 0))
        let maxY = min(frame.visible.maxY, frame.fade.maxY - (fades.bottom ? frame.width : 0))
        return slot.minX >= minX - tolerance && slot.maxX <= maxX + tolerance
            && slot.minY >= frame.visible.minY - tolerance && slot.maxY <= maxY + tolerance
    }

    /// The fade and the slots for `layout` (at the zoom it's drawn at) where a layout point plus `shift` is
    /// its point on the canvas.
    public static func state(_ layout: MapLayout, shift: MapPoint, in frame: Frame) -> State {
        func moved(_ r: MapRect) -> MapRect {
            MapRect(x: r.minX + shift.x, y: r.minY + shift.y, width: r.width, height: r.height)
        }
        let fades = edges(tree: moved(layout.treeBounds), fade: frame.fade)
        var hidden: Set<String> = []
        for empty in layout.empties where !showsWhole(moved(empty.frame), in: frame, fades: fades) {
            hidden.insert(empty.id)
        }
        // A ghost card beside a slot is a button too, with the same dashed edge: whole or not at all.
        for suggestion in layout.suggestions where !showsWhole(moved(suggestion.frame), in: frame, fades: fades) {
            hidden.insert(suggestion.id)
        }
        return State(fades: fades, hiddenEmpties: hidden)
    }

    /// The shift for a camera placement: a layout drawn at `zoom` (the zoom-1 layout scaled), with the
    /// zoom-1 point `center` in the middle of `visible`.
    public static func shift(center: MapPoint, zoom: Double, visible: MapRect) -> MapPoint {
        MapPoint(x: visible.midX - center.x * zoom, y: visible.midY - center.y * zoom)
    }
}
