import StarhopCore
import SwiftUI

/// A card's sky, back to front (share-card.md, Layers): the night; the nebula and the dust, unmasked; the
/// lane, at three times the Star Map's strength; the chart with the path lit, masked so the stars fall back
/// behind the type; and the names of `names`' stars, or none. Every card draws these, the week card too: its
/// whole library zooms far out, so the night's dust keeps a path card's size and spacing there (`dustZoom`).
struct CardSky: View {
    /// The least zoom the night's dust is drawn at on a card: about where a path card draws its sky (Velvet Static to
    /// Tidewater's picture is at 0.49), so its stars are 0.5 to 1.2 pt across, one to each 1,000 pt². A card
    /// zoomed out further, the week card's whole library at 0.17 or a long set at 0.14, keeps that dust rather than
    /// shrinking it under a pixel to a flat black ground (the art director's gate on the week card, 2026-12-02).
    static let dustZoom: CGFloat = 0.5

    let model: NetworkModel
    /// The map band: the chart is at full strength inside it.
    let band: CGRect
    let skyScale: CGFloat
    /// The stars whose names show; nil shows none.
    let names: Set<String>?

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.nightNavy
                .overlay(alignment: .topLeading) {
                    StarMapSky(model: model, outputScale: skyScale, minimumZoom: Self.dustZoom)
                }
            StarMapChart(model: model, layer: .atmosphere, outputScale: skyScale)
            StarMapChart(model: model, layer: .chart, outputScale: skyScale)
                .mask(mask)
            if let names {
                StarMapChart(model: model, layer: .labels, labelSongIDs: names, outputScale: skyScale)
            }
        }
    }

    /// 40% over the type above the band, rising to 100% across the 20 pt above it, 100% through it, and falling
    /// to 18% over the 20 pt below it and under the type there.
    private var mask: some View {
        let height = ShareCard.size.height
        return LinearGradient(stops: [
            .init(color: .white.opacity(0.4), location: (band.minY - 20) / height),
            .init(color: .white, location: band.minY / height),
            .init(color: .white, location: band.maxY / height),
            .init(color: .white.opacity(0.18), location: (band.maxY + 20) / height),
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// "Made with" and the wordmark on one baseline, then "Free on the App Store": every card's foot, in a
/// `CardBaselineLayout`.
struct CardFooter: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4.5) {
            Text(.shareCardMadeWith)
                .font(.system(size: 14))
                .foregroundStyle(Color.ink2)
            StarhopWordmark(cap: 11)
        }
        .onCardBaseline(ShareCardLayout.footerBaseline)
        Text(.shareCardStore)
            .font(.system(size: 13))
            .foregroundStyle(Color.ink2)
            .onCardBaseline(ShareCardLayout.storeBaseline)
    }
}

/// Measures a card's type as it's drawn, so lines can be broken and cut before they're set.
enum CardText {
    /// Whether `text` fits a card's line (the width between its margins) in `font`.
    static func fits(_ text: String, font: Any, width: CGFloat = ShareCardLayout.width) -> Bool {
        NSAttributedString(string: text, attributes: [.font: font]).size().width <= width
    }

    /// `text` broken between words into at most `limit` lines. The last line takes what's left, for its `Text`
    /// to cut at the end; a word wider than a line keeps a line of its own, and the `Text` cuts it.
    static func lines(_ text: String, font: Any, limit: Int) -> [String] {
        var words = text.split(whereSeparator: \.isWhitespace)[...]
        var lines: [String] = []
        while !words.isEmpty, lines.count < limit - 1 {
            var line = String(words.removeFirst())
            while let word = words.first, fits(line + " " + word, font: font) {
                line += " " + word
                words.removeFirst()
            }
            lines.append(line)
        }
        if !words.isEmpty { lines.append(words.joined(separator: " ")) }
        return lines
    }
}

private struct CardBaseline: LayoutValueKey {
    static let defaultValue: CGFloat = 0
}

extension View {
    /// Sets this line of a card's type on `baseline`, with the captions' faint shadow (share-card.md, The type).
    func onCardBaseline(_ baseline: CGFloat) -> some View {
        shadow(color: .black.opacity(0.55), radius: 2.5, x: 0, y: 1)
            .layoutValue(key: CardBaseline.self, value: baseline)
    }
}

/// A fixed-size print layout: each line of type sits on its own baseline (`onCardBaseline`), from the card's
/// leading margin, one line wide. Type, the mask, and the camera use the same baseline coordinates.
struct CardBaselineLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        ShareCard.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let line = ProposedViewSize(width: ShareCardLayout.width, height: nil)
        for view in subviews {
            let baseline = view.dimensions(in: line)[VerticalAlignment.firstTextBaseline]
            view.place(
                at: CGPoint(x: bounds.minX + ShareCardLayout.margin, y: bounds.minY + view[CardBaseline.self] - baseline),
                anchor: .topLeading, proposal: line
            )
        }
    }
}
