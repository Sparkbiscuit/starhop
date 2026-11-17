import SwiftUI

/// The flames you rate a transition with (docs/design/m1-screens.md, Transition, How It Went): five 26pt
/// flames, leading-aligned; the set ones are `flame.fill` in star gold, the rest `flame` in `ink3`. A tap on
/// flame n sets n, and a tap on the current rating clears it to 0. Each tap gives a selection tick and
/// bounces the tapped flame (neither with Reduce Motion, where the fill just crossfades).
///
/// On touch each flame is a 44pt-wide target, which puts the glyphs 18pt apart rather than the look's 10pt:
/// at 10pt the targets would overlap. With a pointer the glyphs are 10pt apart.
///
/// VoiceOver sees one adjustable element, "Rating", valued "Rated 3 of 5" or "Not rated"; swipe up and down
/// to change it.
struct FlameRating: View {
    /// The flames showing, 0 to 5. The caller owns the value and writes it through when `onChange` fires.
    let rating: Int
    let onChange: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many times each flame has been tapped, so only the tapped one bounces.
    @State private var bounces = [Int](repeating: 0, count: 5)
    @State private var taps = 0

    private static let glyph: CGFloat = 26
    #if os(iOS)
    private static let height: CGFloat = 44
    #else
    private static let height: CGFloat = 32
    #endif
    #if os(iOS)
    private static let pitch: CGFloat = 44
    #else
    private static let pitch: CGFloat = glyph + 10
    #endif

    var body: some View {
        HStack(spacing: 0) {
            ForEach(1...5, id: \.self) { number in
                Button {
                    tap(number)
                } label: {
                    flame(number)
                        .frame(width: Self.pitch, height: Self.height)
                        .contentShape(Rectangle())
                }
                // Not the row's button: each flame is its own target inside the list row.
                .buttonStyle(.plain)
            }
        }
        // The first glyph lines up with the row's text, not 9pt in.
        .padding(.leading, -(Self.pitch - Self.glyph) / 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .sensoryFeedback(.selection, trigger: taps)
        .animation(Motion.standard, value: rating)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(.commandRating))
        .accessibilityValue(rating > 0 ? Text(.ratingSpoken(rating)) : Text(.transitionRatingNone))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: set(min(rating + 1, 5))
            case .decrement: set(max(rating - 1, 0))
            @unknown default: break
            }
        }
        .accessibilityIdentifier("transition.flames")
    }

    private func flame(_ number: Int) -> some View {
        let isSet = number <= rating
        return Image(systemName: isSet ? "flame.fill" : "flame")
            .font(.system(size: Self.glyph))
            .foregroundStyle(isSet ? Color.starGold : Color.ink3)
            .contentTransition(reduceMotion ? .opacity : .symbolEffect(.replace))
            .symbolEffect(.bounce, options: .nonRepeating, value: bounces[number - 1])
    }

    private func tap(_ number: Int) {
        taps += 1
        if !reduceMotion { bounces[number - 1] += 1 }
        set(number == rating ? 0 : number)
    }

    private func set(_ value: Int) {
        guard value != rating else { return }
        onChange(value)
    }
}
