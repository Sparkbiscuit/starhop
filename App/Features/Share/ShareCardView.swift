import StarhopCore
import SwiftUI

/// A fixed-size print layout. Type, the mask, and the camera use the same baseline coordinates.
///
/// Nothing on it is cut with "…" (docs/design/share-card.md, The title and The list): a path's title takes up to three
/// lines, else "Find a Path"; a set's name the lines it needs; and a row's title wraps under itself, the list growing up
/// into the map band down to a 160 pt band, past which it ends with "and N more" (`ShareCardType`). A set's long name
/// takes the band down with it, but never under 139 pt, past which its room comes from the list; one too long to leave
/// that over a single row isn't drawn, and the subtitle takes its place (`init`).
struct ShareCardLayout {
    static let margin: CGFloat = 22
    static let width = ShareCard.size.width - 2 * margin
    static let titleBaseline: CGFloat = 100
    static let titlePitch: CGFloat = 28
    static let footerBaseline: CGFloat = 536
    static let storeBaseline: CGFloat = 554

    let titleLines: [String]
    let rowSize: CGFloat
    let rowPitch: CGFloat
    /// A row's own lines, when its title wraps: the type's leading, 22 pt at 17 pt, so it reads as one row (the gate,
    /// 2026-12-02); a set's 15 pt rows are already at their type's leading.
    let rowLinePitch: CGFloat
    let subtitleBaseline: CGFloat
    /// The rows' numbers' column (a numbered list) and where their titles start.
    let keyInset: CGFloat
    let titleInset: CGFloat
    /// The listed rows' titles, each in the lines it wraps to, and each row's first baseline.
    let rowLines: [[String]]
    let rowBaselines: [CGFloat]
    /// The songs left out of the list, and "and N more"'s baseline when it shows.
    let remainingCount: Int
    let moreBaseline: CGFloat?
    let band: CGRect

    init(_ card: ShareCard, notation: KeyNotation) {
        rowSize = card.numbered ? 14 : 17
        rowPitch = card.numbered ? 15 : 28
        rowLinePitch = card.numbered ? 15 : 22
        let details = card.details
        let rowFont = StarMapFont.systemFont(ofSize: rowSize, weight: .semibold)
        keyInset = card.numbered ? 22 : 0
        let widestKey = card.rows.prefix(details.listedCount).compactMap(\.key).map {
            NSAttributedString(string: Camelot.formatKey($0, notation: notation), attributes: [.font: rowFont]).size().width
        }.max() ?? 0
        let inset = max(card.numbered ? 56 : 42, keyInset + widestKey + 4)
        titleInset = inset
        // Each row's title in the room its key and tempo leave it, wrapped whole.
        let size = rowSize
        let bpmFont = StarMapFont.systemFont(ofSize: size, weight: .regular)
        let lines = card.rows.map { row -> [String] in
            let bpm = row.bpm.map {
                NSAttributedString(string: BPMText.whole($0), attributes: [.font: bpmFont]).size().width + size
            } ?? 0
            let column = Double(Self.width - inset - bpm)
            return ShareCardType.wrap(row.title, width: column) { Self.drawnWidth($0, font: rowFont) }
        }
        // A set's or a chain's name takes the lines it needs, and the band gives it room down to 139 pt, a long set's
        // under a two-line name; past that the room comes from the list (`nameFloor`). A path's title stops at three
        // lines, so it keeps the list it had.
        let named = card.destination == nil
        let (pitch, linePitch) = (Double(rowPitch), Double(rowLinePitch))
        let lastBaseline = Double(Self.footerBaseline - (card.numbered ? 24 : 36))
        func makeList(titleLines count: Int) -> ShareCardType.List {
            ShareCardType.list(
                rowLines: lines.map(\.count), limit: details.listedCount, pitch: pitch, linePitch: linePitch,
                lastBaseline: lastBaseline, bandTop: Double(Self.subtitleBaseline(titleLines: count) + 24),
                nameFloor: named ? ShareCardType.nameBandFloor : nil, capHeight: Double(rowFont.capHeight)
            )
        }
        var title = Self.title(card)
        var list = makeList(titleLines: title.count)
        // A name too long to leave the band 139 pt over even one row isn't drawn (whole-names.md: a name reads whole
        // or isn't drawn), as a path's past three lines isn't: the subtitle takes its place. The share sheet and the
        // link still carry it whole. On a long set that's a name past seven lines, about 175 characters (the 1.1 code
        // review: at seven the band went to nothing).
        if named, title.count > 2, !list.keepsFloor {
            title = []
            list = makeList(titleLines: 0)
        }
        titleLines = title
        subtitleBaseline = Self.subtitleBaseline(titleLines: title.count)
        rowLines = Array(lines.prefix(list.listed))
        rowBaselines = list.baselines.map { CGFloat($0) }
        remainingCount = list.remaining
        moreBaseline = list.moreBaseline.map { CGFloat($0) }
        let top = subtitleBaseline + 24
        // Never less than nothing: one row's own title can still be too long for its floor, and the camera frames into
        // this band (`CardCamera.frame`).
        band = CGRect(x: 0, y: top, width: ShareCard.size.width, height: max(0, CGFloat(list.bandBottom) - top))
    }

    /// The subtitle's baseline: 22 pt under the title's last line, or on the title's first baseline when it has none.
    private static func subtitleBaseline(titleLines count: Int) -> CGFloat {
        count == 0 ? titleBaseline : titleBaseline + CGFloat(count - 1) * titlePitch + 22
    }

    /// The title in its lines: a path's (from Find a Path, ending in its destination) up to three, else "Find a Path";
    /// a set's or a chain's name the lines it needs. Broken at words, a path's after " to " so the song it ends on
    /// starts a line (the art director's gate, 2026-12-01), and never inside a word unless one is wider than the line.
    private static func title(_ card: ShareCard) -> [String] {
        let font = StarMapFont.systemFont(ofSize: 24, weight: .bold)
        let measure: (String) -> Double = { drawnWidth($0, font: font) }
        let width = Double(Self.width)
        if let destination = card.destination {
            if let lines = ShareCardType.title(
                card.title, destination: destination, width: width, limit: ShareCardType.pathTitleLimit, measure: measure
            ) {
                return lines
            }
            return [String(localized: .routeTitle)]
        }
        return ShareCardType.title(card.title, destination: nil, width: width, limit: nil, measure: measure)
            ?? [card.title]
    }

    /// `text`'s width as a card draws it in `font`, with a point to spare.
    private static func drawnWidth(_ text: String, font: Any) -> Double {
        Double(ceil(NSAttributedString(string: text, attributes: [.font: font]).size().width) + 1)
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
            CardSky(model: model, band: layout.band, skyScale: skyScale, names: card.isPath ? Set(card.songIDs) : nil)
            type
        }
        .frame(width: ShareCard.size.width, height: ShareCard.size.height)
        .clipped()
    }

    private var type: some View {
        let rows = Array(card.rows.prefix(layout.rowLines.count))
        return CardBaselineLayout {
            ForEach(layout.titleLines.indices, id: \.self) { index in
                // Measured to fit when it was set, so never cut.
                Text(verbatim: layout.titleLines[index])
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.ink1)
                    .fixedSize()
                    .onCardBaseline(ShareCardLayout.titleBaseline + CGFloat(index) * ShareCardLayout.titlePitch)
            }
            Text(card.subtitle)
                .font(.system(size: 15))
                .foregroundStyle(Color.ink2)
                .onCardBaseline(layout.subtitleBaseline)
            ForEach(rows.indices, id: \.self) { index in
                let lines = layout.rowLines[index]
                let baseline = layout.rowBaselines[index]
                row(rows[index], first: lines.first ?? rows[index].title, number: index + 1)
                    .onCardBaseline(baseline)
                // A title too wide for its column wraps under itself, at the type's leading.
                ForEach(lines.indices.dropFirst(), id: \.self) { line in
                    Text(verbatim: lines[line])
                        .font(.system(size: layout.rowSize, weight: .semibold))
                        .foregroundStyle(Color.ink1)
                        .fixedSize()
                        .padding(.leading, layout.titleInset)
                        .onCardBaseline(baseline + CGFloat(line) * layout.rowLinePitch)
                }
            }
            if layout.remainingCount > 0, let baseline = layout.moreBaseline {
                Text(.shareCardMore(layout.remainingCount))
                    .font(.system(size: layout.rowSize, weight: .semibold))
                    .foregroundStyle(Color.ink2)
                    .padding(.leading, layout.titleInset)
                    .onCardBaseline(baseline)
            }
            CardFooter()
        }
        .lineLimit(1)
    }

    /// A row's first line: its number on a numbered list, its key, its title's first line, and its tempo.
    private func row(_ row: ShareCard.Row, first: String, number: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if card.numbered {
                Text(verbatim: String(format: "%02d", number))
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(Color.ink2)
                    .frame(width: layout.keyInset, alignment: .leading)
            }
            Group {
                if let key = row.key {
                    Text(verbatim: Camelot.formatKey(key, notation: notation))
                        .foregroundStyle(KeyPalette.color(key, scheme: ColorScheme.dark))
                } else {
                    StatUnknown(size: layout.rowSize)
                }
            }
            .frame(width: layout.titleInset - layout.keyInset, alignment: .leading)
            Text(verbatim: first)
                .foregroundStyle(Color.ink1)
                .fixedSize()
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
}
