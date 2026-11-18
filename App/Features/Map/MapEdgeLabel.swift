import StarhopCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// A transition's label on the map: the glass pill a hovered line shows, in the style and at the spot the
/// layout gives it (`MapLayout.lineLabel`, StarhopCore's MapLineLabels), so it never covers a card, a line or
/// another label (Nick, build 143: "the labels are overlapping a bit"). Three styles, by the room there is:
///
/// - **full:** the status glyph (a mashup, an idea or a heard one), how the keys and tempos relate, and the
///   flames, as the pill always was;
/// - **compact:** the status glyph and the flames;
/// - **mark:** the flames and their number, or the status glyph on a line with none.
///
/// The pill is drawn in exactly the box the layout placed (`size`), so what was checked for room is what's
/// on screen; its type follows Dynamic Type, which is why the sizes are measured (`MapEdgeLabelSizing`)
/// rather than assumed, and a text size that leaves no room for any style leaves the line with no pill.
struct MapEdgePill: View {
    let transition: StarhopCore.Transition
    let from: Song
    let to: Song
    let style: MapLineLabel.Style
    let size: CGSize

    var body: some View {
        content
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, style == .full ? 10 : 8)
            .frame(width: size.width, height: size.height)
            .glassEffect(.regular, in: .capsule)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        switch style {
        case .full:
            HStack(spacing: 6) {
                if let glyph = MapEdgeLabelSizing.statusGlyph(transition, always: false) { glyphView(glyph) }
                RelationChips(from: from, to: to, transition: transition, proven: MapText.isProven(transition))
                Flames(transition.rating.value)
            }
        case .compact:
            HStack(spacing: 4) {
                if let glyph = MapEdgeLabelSizing.statusGlyph(transition, always: transition.rating.value == 0) {
                    glyphView(glyph)
                }
                Flames(transition.rating.value)
            }
        case .mark:
            if transition.rating.value > 0 {
                HStack(spacing: 2) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 11 * MapEdgeLabelSizing.textScale, weight: .semibold))
                        .foregroundStyle(Color.starGold)
                    Text(verbatim: "\(transition.rating.value)")
                        .font(.caption2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.ink2)
                }
            } else if let glyph = MapEdgeLabelSizing.statusGlyph(transition, always: true) {
                glyphView(glyph)
            }
        }
    }

    private func glyphView(_ name: String) -> some View {
        Image(systemName: name)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.ink2)
    }
}

/// How big each style of a line's label is, at the text size now (`MapLabelSizes`). Measured from the same
/// fonts the pill draws in, a little generously, so the layout's check for room is the pill's.
@MainActor
enum MapEdgeLabelSizing {
    /// How much the system's caption text has grown past its default: 1 on the Mac, which has no Dynamic
    /// Type, and at the default size on iOS.
    static var textScale: CGFloat {
        #if canImport(UIKit)
        max(1, UIFont.preferredFont(forTextStyle: .caption1).pointSize / 12)
        #else
        1
        #endif
    }

    /// The status glyph a label shows: `always` for the styles with nothing else to say on an unrated line.
    /// The full style leaves a tested or played line to its flames and chips, as the pill always did.
    static func statusGlyph(_ transition: StarhopCore.Transition, always: Bool) -> String? {
        if transition.kind == .mashup { return "arrow.triangle.merge" }
        switch transition.status {
        case .idea: return "lightbulb"
        case .heard: return "ear"
        case .tested: return always ? "checkmark" : nil
        case .played: return always ? "checkmark.circle.fill" : nil
        }
    }

    /// The three sizes for one line, in points (the layout's, which a label's type doesn't scale with).
    static func sizes(transition: StarhopCore.Transition, from: Song, to: Song) -> MapLabelSizes {
        let s = Double(textScale)
        let rating = transition.rating.value
        let flames = rating > 0 ? Double(rating) * (11 * s * 0.95 + 1) - 1 : 0
        let glyph = 13 * s
        func glyphs(_ always: Bool) -> Double { statusGlyph(transition, always: always) == nil ? 0 : glyph }

        // The chips: each its text plus 12, 4 apart.
        let key = Camelot.keyRelation(from.effectiveKey, to.effectiveKey)
        let tempo = Camelot.tempoRelation(from.effectiveBPM, to.effectiveBPM)
        var chips: [Double] = []
        if key.kind != .unknown { chips.append(chipWidth(RelationChips.chipKeyLabel(key))) }
        if let tempo { chips.append(chipWidth(RelationChips.tempoLabel(tempo))) }
        let chipRow = chips.reduce(0, +) + 4 * Double(max(0, chips.count - 1))

        func row(_ parts: [Double], spacing: Double) -> Double {
            let present = parts.filter { $0 > 0 }
            return present.reduce(0, +) + spacing * Double(max(0, present.count - 1))
        }
        let fullWidth = 20 + row([glyphs(false), chipRow, flames], spacing: 6)
        let compactWidth = 16 + row([glyphs(transition.rating.value == 0), flames], spacing: 4)
        let digit = 7 * s
        let markWidth = 16 + (rating > 0 ? 11 * s * 0.95 + 2 + digit : glyph)

        let full = MapSize(width: ceil(max(fullWidth, 44)), height: ceil(14 + chipHeight))
        let compact = MapSize(width: ceil(max(compactWidth, 28)), height: ceil(12 + 11 * s))
        let mark = MapSize(width: ceil(max(markWidth, 26)), height: ceil(8 + 11 * s))
        // Each style is never wider or taller than the one above it, so a tighter fit never needs more room.
        let clampedCompact = MapSize(width: min(compact.width, full.width), height: min(compact.height, full.height))
        let clampedMark = MapSize(
            width: min(mark.width, clampedCompact.width), height: min(mark.height, clampedCompact.height)
        )
        return MapLabelSizes { _, style in
            switch style {
            case .full: full
            case .compact: clampedCompact
            case .mark: clampedMark
            }
        }
    }

    // MARK: Measuring

    private static var chipFont: PlatformFont {
        #if canImport(UIKit)
        UIFont.monospacedSystemFont(ofSize: UIFont.preferredFont(forTextStyle: .caption2).pointSize, weight: .medium)
        #else
        NSFont.monospacedSystemFont(ofSize: NSFont.preferredFont(forTextStyle: .caption2).pointSize, weight: .medium)
        #endif
    }

    /// A chip's width: its text in the chip font, and 6 of padding each side.
    private static func chipWidth(_ text: String) -> Double {
        NSAttributedString(string: text, attributes: [.font: chipFont])
            .boundingRect(
                with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin], context: nil
            )
            .width.rounded(.up) + 12
    }

    /// A chip's height: a line of the chip font and 2 above and below.
    private static var chipHeight: Double { Double(chipFont.ascender - chipFont.descender + chipFont.leading).rounded(.up) + 4 }

    #if canImport(UIKit)
    private typealias PlatformFont = UIFont
    #else
    private typealias PlatformFont = NSFont
    #endif
}
