import StarhopCore
import SwiftUI

/// The week card's print layout (week-card.md, What it shows), in the share card's coordinates: the title at
/// 100 pt, the dates 26 pt under it, the map band, the count at 420 pt, what else 26 pt under it, the best new mix
/// 22 pt under that, and the footer. A best new mix that needs more room raises the count and the band's bottom
/// with it, so it keeps 24 pt clear of the footer (`WeekCardColumn`). One too long for five lines is left out.
struct WeekCardLayout {
    static let datesBaseline = ShareCardLayout.titleBaseline + 26
    /// The band's top: 24 pt under the dates' baseline. It never moves.
    static let bandTop = datesBaseline + 24
    /// The best new mix's type, and the smallest it goes to keep two very long titles whole.
    static let bestSize: CGFloat = 17
    static let bestSmallest: CGFloat = 15

    /// What else, "5 tried · 8 new songs · 1 set"; nil when every part is zero.
    let details: String?
    /// The best new mix, broken into lines; nil without one, or when it won't go in five lines.
    let best: BestLines?
    /// The count, what else and the best new mix on their baselines.
    let column: WeekCardColumn
    /// From 24 pt under the dates' baseline to 24 pt above the count's cap top.
    let band: CGRect

    init(_ card: WeekCard, locale: Locale) {
        details = card.details(locale: locale)
        let best = card.best.flatMap { BestLines($0, locale: locale) }
        self.best = best
        let bestFont = StarMapFont.systemFont(ofSize: best?.size ?? Self.bestSize, weight: .semibold)
        column = WeekCardColumn(
            hasDetails: details != nil, bestLines: best?.lines.count ?? 0, bestDescent: Double(-bestFont.descender),
            countCapHeight: Double(StarMapFont.systemFont(ofSize: 34, weight: .semibold).capHeight),
            footerBaseline: Double(ShareCardLayout.footerBaseline),
            footerCapHeight: Double(StarMapFont.systemFont(ofSize: 14, weight: .regular).capHeight)
        )
        band = CGRect(
            x: 0, y: Self.bandTop, width: ShareCard.size.width, height: CGFloat(column.bandBottom) - Self.bandTop
        )
    }

    /// "Best new mix: Glasshouse into Low Orbit" and the rating star, broken between words so long titles wrap
    /// under themselves, never cut with "…": the label regular, the titles semibold, and room on the last line for
    /// the star, so it never sits on a line alone. A pair too long for three lines at 17 pt steps down to 15 pt,
    /// and past three lines there takes up to five (`WeekCardColumn.bestSize`).
    struct BestLines {
        /// A stretch of a line: the label's words, or a title's.
        struct Run: Hashable {
            let text: String
            let isTitle: Bool
        }

        let lines: [[Run]]
        let size: CGFloat
        /// The room between the last word and the star: a space.
        let starGap: CGFloat

        /// Nil for a pair that won't go in five lines even at 15 pt: the line is left out whole, as in a week without
        /// a best new mix, and never merged into a last line that `Text` cuts (week-card.md, Room above the footer).
        init?(_ best: WeekCard.Best, locale: Locale) {
            let parts = Self.parts(from: best.fromTitle, to: best.toTitle, locale: locale)
            var made: [CGFloat: [[Run]]] = [:]
            func lines(at size: CGFloat) -> [[Run]] {
                if let known = made[size] { return known }
                let lines = Self.lines(parts, size: size)
                made[size] = lines
                return lines
            }
            guard let size = WeekCardColumn.bestSize(
                largest: Double(WeekCardLayout.bestSize), smallest: Double(WeekCardLayout.bestSmallest),
                lines: { lines(at: CGFloat($0)).count }
            ) else { return nil }
            self.lines = lines(at: CGFloat(size))
            self.size = CGFloat(size)
            starGap = Self.width([Run(text: " ", isTitle: false)], size: CGFloat(size))
        }

        /// `weekCard.best` as runs, cut round its two titles in whichever order the language puts them.
        static func parts(from a: String, to b: String, locale: Locale) -> [Run] {
            let markA = "\u{E000}"
            let markB = "\u{E001}"
            var resource = LocalizedStringResource.weekCardBest(markA, markB)
            resource.locale = locale
            let template = String(localized: resource)
            guard let rangeA = template.range(of: markA), let rangeB = template.range(of: markB) else {
                let whole = template.replacingOccurrences(of: markA, with: a).replacingOccurrences(of: markB, with: b)
                return [Run(text: whole, isTitle: false)]
            }
            let aFirst = rangeA.lowerBound < rangeB.lowerBound
            let (r1, r2) = aFirst ? (rangeA, rangeB) : (rangeB, rangeA)
            return [
                Run(text: String(template[..<r1.lowerBound]), isTitle: false),
                Run(text: aFirst ? a : b, isTitle: true),
                Run(text: String(template[r1.upperBound..<r2.lowerBound]), isTitle: false),
                Run(text: aFirst ? b : a, isTitle: true),
                Run(text: String(template[r2.upperBound...]), isTitle: false),
            ].filter { !$0.text.isEmpty }
        }

        /// The runs broken between words into lines of the card's width at `size`, with room for the star after the
        /// last word: on one line if it fits; else before the second title, so it reads whole on the second line, when
        /// each half fits its line (as the share card breaks a path's title before its destination); else greedily,
        /// the last word going down with the star where there's no room for it.
        static func lines(_ runs: [Run], size: CGFloat) -> [[Run]] {
            // Words as runs, each word's space kept at its end so a line reads as it was written; and the word the
            // second title starts, when it starts one.
            var words: [[Run]] = [[]]
            var secondTitleWord: Int?
            let secondTitle = runs.lastIndex(where: \.isTitle)
            for (index, run) in runs.enumerated() {
                if index == secondTitle, words[words.count - 1].isEmpty { secondTitleWord = words.count - 1 }
                var piece = ""
                for character in run.text {
                    piece.append(character)
                    if character == " " {
                        words[words.count - 1].append(Run(text: piece, isTitle: run.isTitle))
                        words.append([])
                        piece = ""
                    }
                }
                if !piece.isEmpty { words[words.count - 1].append(Run(text: piece, isTitle: run.isTitle)) }
            }
            if words.last?.isEmpty == true { words.removeLast() }
            let starRoom = width([Run(text: " ", isTitle: false)], size: size) + size
            func fits(_ line: [Run], star: Bool = false) -> Bool {
                width(trimmed(line), size: size) + (star ? starRoom : 0) <= ShareCardLayout.width
            }
            func finished(_ lines: [[Run]]) -> [[Run]] { lines.map(trimmed).map(merged) }

            let whole = Array(words.joined())
            if fits(whole, star: true) { return finished([whole]) }
            if let split = secondTitleWord, split > 0 {
                let head = Array(words[..<split].joined())
                let tail = Array(words[split...].joined())
                if fits(head), fits(tail, star: true) { return finished([head, tail]) }
            }
            var lines: [[Run]] = []
            var line: [Run] = []
            for word in words {
                if line.isEmpty || fits(line + word) {
                    line += word
                } else {
                    lines.append(line)
                    line = word
                }
            }
            if !line.isEmpty { lines.append(line) }
            if let last = lines.last, !fits(last, star: true), let lastWord = words.last, last.count > lastWord.count {
                lines[lines.count - 1] = Array(last.dropLast(lastWord.count))
                lines.append(lastWord)
            }
            return finished(lines)
        }

        /// The line without the space at its end.
        private static func trimmed(_ line: [Run]) -> [Run] {
            guard let last = line.last, last.text.hasSuffix(" ") else { return line }
            let text = String(last.text.dropLast())
            return Array(line.dropLast()) + (text.isEmpty ? [] : [Run(text: text, isTitle: last.isTitle)])
        }

        /// Neighbouring runs of one kind as one.
        private static func merged(_ line: [Run]) -> [Run] {
            line.reduce(into: []) { runs, run in
                if let last = runs.last, last.isTitle == run.isTitle {
                    runs[runs.count - 1] = Run(text: last.text + run.text, isTitle: run.isTitle)
                } else {
                    runs.append(run)
                }
            }
        }

        static func width(_ runs: [Run], size: CGFloat) -> CGFloat {
            let text = NSMutableAttributedString()
            for run in runs {
                let font = StarMapFont.systemFont(ofSize: size, weight: run.isTitle ? .semibold : .regular)
                text.append(NSAttributedString(string: run.text, attributes: [.font: font]))
            }
            return text.size().width
        }
    }
}

/// The week card (week-card.md): the share card's sky, type and footer for a week of work. The whole library's
/// sky at a quarter with the week's stars and transitions lit; "This week in Starhop" and the dates over it;
/// the count, what else, and the best new mix with its rating star, the card's one gold thing.
struct WeekCardView: View {
    let card: WeekCard
    let layout: WeekCardLayout
    let model: NetworkModel
    let skyScale: CGFloat
    let locale: Locale

    @Environment(\.self) private var environment

    var body: some View {
        ZStack(alignment: .topLeading) {
            // The best new mix's two names, while its line shows.
            CardSky(
                model: model, band: layout.band, skyScale: skyScale,
                names: layout.best == nil ? nil : card.best.map { Set([$0.fromID, $0.toID]) }
            )
            type
        }
        .frame(width: ShareCard.size.width, height: ShareCard.size.height)
        .clipped()
    }

    private var type: some View {
        let column = layout.column
        let days = WeekCard.days(endingAt: card.now, locale: locale)
        return CardBaselineLayout {
            Text(.weekCardTitle)
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Color.ink1)
                .minimumScaleFactor(0.8)
                .onCardBaseline(ShareCardLayout.titleBaseline)
            Text(.weekCardDates(days.first, days.last))
                .font(.system(size: 17))
                .foregroundStyle(Color.ink2)
                .onCardBaseline(WeekCardLayout.datesBaseline)
            // "128 transitions saved" is wider than the line at 34 pt: a first week's count shrinks to fit, never cut.
            Text(.weekCardSaved(card.saved))
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color.ink1)
                .minimumScaleFactor(0.6)
                .onCardBaseline(CGFloat(column.countBaseline))
            if let details = layout.details {
                Text(verbatim: details)
                    .font(.system(size: 17))
                    .foregroundStyle(Color.ink2)
                    .minimumScaleFactor(0.8)
                    .onCardBaseline(CGFloat(column.detailsBaseline))
            }
            if let best = layout.best, let rating = card.best?.rating {
                ForEach(best.lines.indices, id: \.self) { index in
                    bestLine(best, index, rating: rating)
                        .onCardBaseline(CGFloat(column.bestBaseline + Double(index) * WeekCardColumn.bestPitch))
                }
            }
            CardFooter()
        }
        .lineLimit(1)
        .truncationMode(.tail)
    }

    /// A line of the best new mix; the last carries the rating star, centred on the capitals as the pair card's.
    private func bestLine(_ best: WeekCardLayout.BestLines, _ index: Int, rating: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: best.starGap) {
            Text(attributed(best.lines[index], size: best.size))
            if index == best.lines.count - 1 {
                let cap = StarMapFont.systemFont(ofSize: best.size, weight: .regular).capHeight
                RatingStarMark(rating, width: best.size)
                    .alignmentGuide(.firstTextBaseline) { d in d.height / 2 + cap / 2 }
            }
        }
    }

    /// The label's words regular in ink2, the titles semibold in ink1, each run carrying the colour drawn (an asset
    /// colour inside an attributed string can read as its light variant: `BoothBandLine`).
    private func attributed(_ runs: [WeekCardLayout.BestLines.Run], size: CGFloat) -> AttributedString {
        let label = Color(Color.ink2.resolve(in: environment))
        let title = Color(Color.ink1.resolve(in: environment))
        return runs.reduce(into: AttributedString()) { text, run in
            var part = AttributedString(run.text)
            part.font = .system(size: size, weight: run.isTitle ? .semibold : .regular)
            part.foregroundColor = run.isTitle ? title : label
            text += part
        }
    }
}
