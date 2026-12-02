import StarhopCore
import SwiftUI

/// The pair card's print layout (pair-card.md, What it shows), in the share card's coordinates: the question
/// at the title's baseline, the map band under it, the verdict at 420 pt, the reason under it, the footer.
struct PairCardLayout {
    static let verdictBaseline: CGFloat = 420
    static let reasonBaseline: CGFloat = verdictBaseline + 26
    static let reasonPitch: CGFloat = 22
    /// The reason takes three lines at most.
    static let reasonLimit = 3
    /// Proven's rating star, and the room between it and the word.
    static let starWidth: CGFloat = 30
    static let starGap: CGFloat = 10

    let questionLines: [String]
    let reasonLines: [String]
    /// The verdict's cap height, which sets the band's foot and centres the rating star on the word.
    let verdictCap: CGFloat
    let band: CGRect

    init(_ card: PairCard) {
        questionLines = Self.question(from: card.fromTitle, to: card.toTitle)
        reasonLines = Self.reason(card.reasons, basis: card.basis, font: StarMapFont.systemFont(ofSize: 17, weight: .regular))
        verdictCap = StarMapFont.systemFont(ofSize: 34, weight: .semibold).capHeight
        // From 24 pt under the question's last baseline to 24 pt above the verdict's cap top.
        let top = ShareCardLayout.titleBaseline + CGFloat(questionLines.count - 1) * ShareCardLayout.titlePitch + 24
        let bottom = Self.verdictBaseline - verdictCap - 24
        band = CGRect(x: 0, y: top, width: ShareCard.size.width, height: bottom - top)
    }

    /// The question on one line if it fits; else broken after the first song, so the second reads whole on the
    /// second line ("Will Glasshouse" over "mix into Low Orbit?"). A song too long even so is cut at its end with
    /// an ellipsis, and the rest of its line, the question mark too, stays.
    private static func question(from a: String, to b: String) -> [String] {
        let font = StarMapFont.systemFont(ofSize: 24, weight: .bold)
        let whole = String(localized: .pairCardTitle(a, b))
        if CardText.fits(whole, font: font) { return [whole] }
        // The question with a marker for each song, broken after whichever comes first in this language.
        let markA = "\u{E000}"
        let markB = "\u{E001}"
        let template = String(localized: .pairCardTitle(markA, markB))
        guard let rangeA = template.range(of: markA), let rangeB = template.range(of: markB) else { return [whole] }
        let aFirst = rangeA.lowerBound < rangeB.lowerBound
        let split = aFirst ? rangeA.upperBound : rangeB.upperBound
        let head = template[..<split].trimmingCharacters(in: .whitespaces)
        let tail = template[split...].trimmingCharacters(in: .whitespaces)
        return [
            fitted(head, mark: aFirst ? markA : markB, name: aFirst ? a : b, font: font),
            fitted(tail, mark: aFirst ? markB : markA, name: aFirst ? b : a, font: font),
        ]
    }

    /// The reason in up to three lines, built from its clauses (pair-card.md, The verdict and the reason): the
    /// opening clause first (the trick for Needs a trick, else what set the band, as a rule the tempo), what the
    /// reasons are based on ("keys estimated", "based on key only") always last, and the clauses between in their
    /// order while three lines hold. A clause that doesn't fit is left out whole and the next one tried, so
    /// nothing is cut and there's never an ellipsis. Its first letter is a capital: the line stands on its own.
    static func reason(_ reasons: [String], basis: [String], font: Any) -> [String] {
        // The lines with `head`, then `tail`, or nil when they take more than three.
        func set(_ head: [String], _ tail: [String]) -> [String]? {
            let line = (head + tail).joined(separator: ", ")
            return CardText.wrapped(line.prefix(1).uppercased() + line.dropFirst(), font: font, limit: reasonLimit)
        }
        var head: [String] = []
        var tail: [String] = []
        var lines: [String] = []
        // The opening clause, then the basis, each only if it fits whole (both always do but for a title that
        // takes lines on its own); then the rest in their order, each that still fits.
        if let opening = reasons.first, let next = set([opening], []) {
            head = [opening]
            lines = next
        }
        for clause in basis {
            guard let next = set(head, tail + [clause]) else { continue }
            tail.append(clause)
            lines = next
        }
        for clause in reasons.dropFirst() {
            guard let next = set(head + [clause], tail) else { continue }
            head.append(clause)
            lines = next
        }
        return lines
    }

    /// `line` with `name` in place of `mark`, the name cut at its end with an ellipsis until the line fits.
    private static func fitted(_ line: String, mark: String, name: String, font: Any) -> String {
        let full = line.replacingOccurrences(of: mark, with: name)
        if CardText.fits(full, font: font) { return full }
        var cut = name
        while !cut.isEmpty {
            cut.removeLast()
            let candidate = line.replacingOccurrences(of: mark, with: cut.trimmingCharacters(in: .whitespaces) + "…")
            if CardText.fits(candidate, font: font) { return candidate }
        }
        return line.replacingOccurrences(of: mark, with: "…")
    }
}

/// The pair card (pair-card.md): the share card's sky, type and footer, for two songs and the mix check's
/// answer. The question, 24 pt bold; the map band with the two stars, their hop and both names; the verdict,
/// 34 pt semibold in its band's colour (Proven in ink1, with the rating star, the card's one gold thing); the
/// reason, 17 pt in ink2, up to three lines.
struct PairCardView: View {
    let card: PairCard
    let layout: PairCardLayout
    let model: NetworkModel
    let skyScale: CGFloat

    var body: some View {
        ZStack(alignment: .topLeading) {
            CardSky(model: model, band: layout.band, skyScale: skyScale, names: Set(card.songIDs))
            type
        }
        .frame(width: ShareCard.size.width, height: ShareCard.size.height)
        .clipped()
    }

    private var type: some View {
        CardBaselineLayout {
            ForEach(layout.questionLines.indices, id: \.self) { index in
                Text(verbatim: layout.questionLines[index])
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.ink1)
                    .onCardBaseline(ShareCardLayout.titleBaseline + CGFloat(index) * ShareCardLayout.titlePitch)
            }
            verdict
                .onCardBaseline(PairCardLayout.verdictBaseline)
            ForEach(layout.reasonLines.indices, id: \.self) { index in
                // Measured to fit when it was set, so never cut to an ellipsis.
                Text(verbatim: layout.reasonLines[index])
                    .font(.system(size: 17))
                    .foregroundStyle(Color.ink2)
                    .fixedSize()
                    .onCardBaseline(PairCardLayout.reasonBaseline + CGFloat(index) * PairCardLayout.reasonPitch)
            }
            CardFooter()
        }
        .lineLimit(1)
        .truncationMode(.tail)
    }

    /// The band's word, or Proven with its rating star after it, centred on the word's capitals.
    private var verdict: some View {
        HStack(alignment: .firstTextBaseline, spacing: PairCardLayout.starGap) {
            Text(verbatim: card.word)
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(color)
            if case let .proven(rating) = card.verdict, rating > 0 {
                RatingStarMark(rating, width: PairCardLayout.starWidth)
                    .alignmentGuide(.firstTextBaseline) { [cap = layout.verdictCap] d in d.height / 2 + cap / 2 }
            }
        }
    }

    /// The band's colour as the app sets the word (`MixCheckText.color`), with Unlikely in Hard's rose: on the
    /// card "No" is an answer too. Proven is ink1, so the rating star is the one gold thing.
    private var color: Color {
        switch card.verdict {
        case .proven: Color.ink1
        case let .band(band):
            switch band {
            case .shouldWork: Color.bandGood
            case .needsTrick, .worthATry: Color.bandTrick
            case .hard, .unlikely: Color.bandHard
            case .proven, .unknown: Color.ink1
            }
        }
    }
}
