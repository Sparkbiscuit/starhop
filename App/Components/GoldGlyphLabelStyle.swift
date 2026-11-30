import SwiftUI

/// A label whose glyph is `goldText` and whose title takes the surrounding colour: the locked flow chart's
/// See Plans (App/Features/Sets/SetFlowChart.swift). Gold means the hop and the one primary action, so a
/// secondary button's glyph may be gold but its words never are.
struct GoldGlyphLabelStyle: LabelStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.foregroundStyle(isEnabled ? Color.goldText : Color.ink3)
            configuration.title
        }
    }
}
