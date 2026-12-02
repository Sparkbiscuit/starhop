import SwiftUI

/// The star you rate a transition with (docs/design/rating-mark.md). Each point has a sector that
/// reaches past its tip. Tapping the current point clears the rating. VoiceOver can adjust the whole
/// star in one element.
struct RatingStar: View {
    let rating: Int
    let onChange: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let width: CGFloat = 50
    private static let targetRadius: CGFloat = 44

    var body: some View {
        RatingStarMark(rating, width: Self.width, reveal: reduceMotion ? .fade : .radial)
            .animation(.easeOut(duration: 0.2), value: rating)
            .keyframeAnimator(initialValue: CGFloat(1), trigger: rating) { [reduceMotion] star, scale in
                star.scaleEffect(reduceMotion ? 1 : scale)
            } keyframes: { _ in
                CubicKeyframe(1.06, duration: 0.1)
                CubicKeyframe(1, duration: 0.2)
            }
            // The target is centred on the star's rotation point. The visible star leads the row.
            .offset(y: -RatingStarGeometry.centerOffset(width: Self.width))
            .frame(width: 2 * Self.targetRadius, height: 2 * Self.targetRadius)
            .contentShape(Circle())
            .gesture(SpatialTapGesture().onEnded { tap(at: $0.location) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(.commandRating))
            .accessibilityValue(rating > 0 ? Text(.ratingSpoken(rating)) : Text(.transitionRatingNone))
            .accessibilityAction { set(rating >= 5 ? 0 : rating + 1) }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: set(min(rating + 1, 5))
                case .decrement: set(max(rating - 1, 0))
                @unknown default: break
                }
            }
            .accessibilityIdentifier("transition.ratingStar")
            .padding(.leading, Self.width / 2 - Self.targetRadius)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tap(at location: CGPoint) {
        let dx = location.x - Self.targetRadius
        let dy = location.y - Self.targetRadius
        // The centre belongs to no point: a tap there (or an activation at the element's centre) does nothing.
        guard hypot(dx, dy) <= Self.targetRadius, hypot(dx, dy) >= 4 else { return }
        let sector = RatingStarGeometry.sector
        let angle = atan2(dy, dx) + .pi / 2 + sector / 2
        let clockwise = (angle + 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
        let point = Int(clockwise / sector) + 1
        Haptics.selection()
        set(point == rating ? 0 : point)
    }

    private func set(_ value: Int) {
        guard value != rating else { return }
        onChange(value)
    }
}
