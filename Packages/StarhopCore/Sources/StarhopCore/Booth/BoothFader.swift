/// The two stable positions of Booth's crossfader (docs/design/booth.md, v3.1). The finger's position
/// sets the latch. The spring's position only draws the cap and cannot set the latch.
public enum BoothFader: Equatable, Sendable {
    case home
    case mixed

    public static func dragPosition(travel: Double, span: Double) -> Double {
        guard span > 0 else { return 0 }
        return 0.6 * travel / span
    }

    public func snapped(at position: Double) -> Self {
        switch self {
        case .home: position > 0.5 ? .mixed : .home
        case .mixed: position < 0.4 ? .home : .mixed
        }
    }

    /// A flick must be moving toward Mixed In and project beyond the same commit point as a drag.
    public func completes(at position: Double, projected: Double) -> Bool {
        snapped(at: position) == .mixed || (position > 1.0 / 3 && projected > max(position, 0.5))
    }

    /// A scroll view's rubber-band curve, with a soft stop of 4% of the track at either end.
    public static func capPosition(_ position: Double) -> Double {
        let stop = 0.04
        func overshoot(_ distance: Double) -> Double {
            (1 - 1 / (0.55 * distance / stop + 1)) * stop
        }
        if position < 0 { return -overshoot(-position) }
        if position > 1 { return 1 + overshoot(position - 1) }
        return position
    }
}
