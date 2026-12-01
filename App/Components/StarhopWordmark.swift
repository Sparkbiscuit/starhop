import SwiftUI

/// The wordmark (docs/design/wordmark/final: round 5b, signed off by Nick on 2026-12-01). It's "Starhop" in
/// Starhop's face with its own r, whose arm fades to gold behind the h, and a comet leaves the h. Nick wants the
/// comet everywhere it can go. The app draws it in About's header (`AboutHeader`) and as the iPad sidebar's
/// title, large and inline (`RegularRoot`). The Mac's About panel keeps the system's text: Apple's panel takes
/// the name only as a string.
///
/// It's drawn at 10 pt of cap height or more; under 10 the comet goes, and the app doesn't go there. The kit has a
/// file at 12, 20, 32 and 64 pt of cap, each drawn for its size (between 10 and 20 the star is sized optically,
/// and the stardust's grain is sized for each). It draws the nearest one the kit's README allows: 12 up to 16,
/// then the one it scales up by half at most. Each image set holds night (dark) and day (light), vector, at a
/// single scale.
///
/// It stands on a line of text by its baseline (`lastTextBaseline`), and VoiceOver reads it as text, "Starhop".
struct StarhopWordmark: View {
    /// The cap height, in points: 10 or more.
    let cap: CGFloat

    var body: some View {
        let k = cap / Self.capUnits
        Image(Self.file(cap: cap))
            .resizable()
            .frame(width: Self.widthUnits * k, height: Self.heightUnits * k)
            .alignmentGuide(.lastTextBaseline) { d in d.height - Self.baselineUnits * k }
            .alignmentGuide(.firstTextBaseline) { d in d.height - Self.baselineUnits * k }
            .accessibilityRepresentation {
                Text(.appName)
            }
    }

    /// The files' frame in the face's units (Tools/promo/identity/round5b.swift, `exportKit`). The cap is 700
    /// units. The frame runs from 10 units left of the word to 3615, and from 220 under the baseline to 990
    /// over it; the star and its light take the room above the cap.
    private static let capUnits: CGFloat = 700
    private static let widthUnits: CGFloat = 3625
    private static let heightUnits: CGFloat = 1210
    private static let baselineUnits: CGFloat = 220

    /// The frame's top to the cap top, at this cap height: the room the star takes above the word.
    static func overCap(_ cap: CGFloat) -> CGFloat {
        (heightUnits - baselineUnits - capUnits) * cap / capUnits
    }

    /// The baseline to the frame's bottom, at this cap height.
    static func underBaseline(_ cap: CGFloat) -> CGFloat {
        baselineUnits * cap / capUnits
    }

    /// The frame's size at this cap height.
    static func size(_ cap: CGFloat) -> CGSize {
        CGSize(width: widthUnits * cap / capUnits, height: heightUnits * cap / capUnits)
    }

    /// The 12 pt file up to 16 pt of cap (the README: "from 10 to about 16"), then the smallest file that scales up
    /// to the cap by half at most.
    private static func file(cap: CGFloat) -> ImageResource {
        if cap < 16 { return .wordmark12 }
        if cap <= 20 * 1.5 { return .wordmark20 }
        if cap <= 32 * 1.5 { return .wordmark32 }
        return .wordmark64
    }
}
