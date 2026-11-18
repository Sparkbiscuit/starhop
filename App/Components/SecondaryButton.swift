import SwiftUI

/// The secondary action beside a screen's one gold fill (desk 2026-11-17-whole-app, item 3): a `surface2`
/// fill, an `ink1` label and a `goldText` glyph. Gold means the hop and the one primary action, so a
/// secondary button never fills gold or labels itself in gold.
struct SecondaryButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat? = nil
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(GoldGlyphLabelStyle())
            .foregroundStyle(isEnabled ? Color.ink1 : Color.ink3)
            .background {
                if let cornerRadius {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).fill(Color.surface2)
                } else {
                    Capsule().fill(Color.surface2)
                }
            }
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? Motion.pressScale : 1)
            .animation(Motion.press.animation(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}

/// A label whose glyph is `goldText` and whose title takes the surrounding colour.
struct GoldGlyphLabelStyle: LabelStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.foregroundStyle(isEnabled ? Color.goldText : Color.ink3)
            configuration.title
        }
    }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    /// `surface2`, `ink1`, a gold glyph: every secondary button.
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
    static func secondary(cornerRadius: CGFloat) -> SecondaryButtonStyle { SecondaryButtonStyle(cornerRadius: cornerRadius) }
}
