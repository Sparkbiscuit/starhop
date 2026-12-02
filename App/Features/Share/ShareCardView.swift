import StarhopCore
import SwiftUI

/// A fixed-size print layout. Type, the mask, and the camera use the same baseline coordinates.
struct ShareCardLayout {
    static let margin: CGFloat = 22
    static let width = ShareCard.size.width - 2 * margin
    static let titleBaseline: CGFloat = 100
    static let titlePitch: CGFloat = 28
    static let footerBaseline: CGFloat = 536

    let titleLines: [String]
    let rowSize: CGFloat
    let rowPitch: CGFloat
    let firstRowBaseline: CGFloat
    let subtitleBaseline: CGFloat
    let band: CGRect

    init(_ card: ShareCard) {
        titleLines = Self.wrapTitle(card.title, destination: card.destination)
        rowSize = card.numbered ? 14 : 17
        rowPitch = card.numbered ? 15 : 28
        let lastRow = Self.footerBaseline - (card.numbered ? 24 : 36)
        let details = card.details
        let count = details.listedCount + (details.remainingCount > 0 ? 1 : 0)
        firstRowBaseline = lastRow - CGFloat(count - 1) * rowPitch
        subtitleBaseline = Self.titleBaseline + CGFloat(titleLines.count - 1) * Self.titlePitch + 22
        let top = subtitleBaseline + 24
        let cap = StarMapFont.systemFont(ofSize: rowSize, weight: .semibold).capHeight
        let bottom = firstRowBaseline - cap - 24
        band = CGRect(x: 0, y: top, width: ShareCard.size.width, height: bottom - top)
    }

    /// Break between words so that a long title can't take room from the list or wrap inside a word.
    private static func wrapTitle(_ title: String, destination: String? = nil) -> [String] {
        let font = StarMapFont.systemFont(ofSize: 24, weight: .bold)
        let words = title.split(whereSeparator: \.isWhitespace)
        func fits(_ text: String) -> Bool {
            NSAttributedString(string: text, attributes: [.font: font]).size().width <= width
        }
        let singleLine = words.joined(separator: " ")
        if fits(singleLine) { return [singleLine] }
        // A path breaks before its destination, so the song it ends on reads whole (the art director's gate,
        // 2026-12-01). The title is the localized "<from> to <to>", so the head is whatever comes before <to>.
        if let destination, title.hasSuffix(destination) {
            let head = String(title.dropLast(destination.count)).trimmingCharacters(in: .whitespaces)
            if !head.isEmpty, fits(head), fits(destination) { return [head, destination] }
        }
        func fittingLine(_ words: ArraySlice<Substring>, suffix: String = "") -> (String, Int) {
            var line = ""
            var count = 0
            for word in words {
                let candidate = line.isEmpty ? String(word) : line + " " + word
                guard fits(candidate + suffix) else { break }
                line = candidate
                count += 1
            }
            return (line + suffix, count)
        }
        // A word wider than the line keeps its line, and the Text cuts it at the end: never "…" alone.
        let (fitted, count) = fittingLine(words[...])
        let first = count == 0 ? String(words[0]) : fitted
        let remaining = words.dropFirst(max(1, count))
        if remaining.isEmpty { return [first] }
        let second = remaining.joined(separator: " ")
        if fits(second) { return [first, second] }
        let (cut, cutCount) = fittingLine(remaining, suffix: "…")
        return [first, cutCount == 0 ? second : cut]
    }
}

struct ShareCardView: View {
    let card: ShareCard
    let layout: ShareCardLayout
    let model: NetworkModel
    let notation: KeyNotation
    let skyScale: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.nightNavy
                .overlay(alignment: .topLeading) {
                    StarMapSky(model: model)
                        .environment(\.displayScale, ShareCard.scale * skyScale)
                        .scaleEffect(skyScale, anchor: .topLeading)
                }
            StarMapChart(model: model, layer: .atmosphere, outputScale: skyScale)
            StarMapChart(model: model, layer: .chart, outputScale: skyScale)
                .mask(chartMask)
            if card.isPath {
                StarMapChart(model: model, layer: .labels, labelSongIDs: Set(card.songIDs), outputScale: skyScale)
            }
            type
        }
        .frame(width: ShareCard.size.width, height: ShareCard.size.height)
        .clipped()
    }

    private var chartMask: some View {
        let height = ShareCard.size.height
        return LinearGradient(stops: [
            .init(color: .white.opacity(0.4), location: (layout.band.minY - 20) / height),
            .init(color: .white, location: layout.band.minY / height),
            .init(color: .white, location: layout.band.maxY / height),
            .init(color: .white.opacity(0.18), location: (layout.band.maxY + 20) / height),
        ], startPoint: .top, endPoint: .bottom)
    }

    private var type: some View {
        let details = card.details
        let rows = card.rows.prefix(details.listedCount)
        let keyInset: CGFloat = card.numbered ? 22 : 0
        let titleInset = max(card.numbered ? 56 : 42, keyInset + widestKey(in: rows) + 4)
        return BaselineLayout {
            ForEach(layout.titleLines.indices, id: \.self) { index in
                Text(verbatim: layout.titleLines[index])
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.ink1)
                    .onCardBaseline(ShareCardLayout.titleBaseline + CGFloat(index) * ShareCardLayout.titlePitch)
            }
            Text(card.subtitle)
                .font(.system(size: 15))
                .foregroundStyle(Color.ink2)
                .onCardBaseline(layout.subtitleBaseline)
            ForEach(rows.indices, id: \.self) { index in
                row(rows[index], number: index + 1, keyInset: keyInset, titleInset: titleInset)
                    .onCardBaseline(layout.firstRowBaseline + CGFloat(index) * layout.rowPitch)
            }
            if details.remainingCount > 0 {
                Text(.shareCardMore(details.remainingCount))
                    .font(.system(size: layout.rowSize, weight: .semibold))
                    .foregroundStyle(Color.ink2)
                    .padding(.leading, titleInset)
                    .onCardBaseline(layout.firstRowBaseline + CGFloat(details.listedCount) * layout.rowPitch)
            }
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
                .onCardBaseline(554)
        }
        .lineLimit(1)
        .truncationMode(.tail)
    }

    private func row(_ row: ShareCard.Row, number: Int, keyInset: CGFloat, titleInset: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if card.numbered {
                Text(verbatim: String(format: "%02d", number))
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(Color.ink2)
                    .frame(width: keyInset, alignment: .leading)
            }
            Group {
                if let key = row.key {
                    Text(verbatim: Camelot.formatKey(key, notation: notation))
                        .foregroundStyle(KeyPalette.color(key, scheme: ColorScheme.dark))
                } else {
                    StatUnknown(size: layout.rowSize)
                }
            }
            .frame(width: titleInset - keyInset, alignment: .leading)
            Text(verbatim: row.title)
                .foregroundStyle(Color.ink1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let bpm = row.bpm {
                Text(verbatim: BPMText.whole(bpm))
                    .font(.system(size: layout.rowSize).monospacedDigit())
                    .foregroundStyle(Color.ink2)
                    .fixedSize()
                    .padding(.leading, layout.rowSize)
            }
        }
        .font(.system(size: layout.rowSize, weight: .semibold))
    }

    private func widestKey(in rows: ArraySlice<ShareCard.Row>) -> CGFloat {
        let font = StarMapFont.systemFont(ofSize: layout.rowSize, weight: .semibold)
        return rows.compactMap(\.key).map {
            NSAttributedString(string: Camelot.formatKey($0, notation: notation), attributes: [.font: font]).size().width
        }.max() ?? 0
    }
}

private struct CardBaseline: LayoutValueKey {
    static let defaultValue: CGFloat = 0
}

private extension View {
    func onCardBaseline(_ baseline: CGFloat) -> some View {
        shadow(color: .black.opacity(0.55), radius: 2.5, x: 0, y: 1)
            .layoutValue(key: CardBaseline.self, value: baseline)
    }
}

private struct BaselineLayout: Layout {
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
