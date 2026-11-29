import SwiftUI

/// A tempo in monospaced digits: whole when it's within 0.05 of a whole number, else one decimal ("128",
/// "127.5"), as the web shows it. `.compact` is the number alone, in the caller's font; `.prominent` adds
/// "BPM" small beside it. No tempo is blank, never a "?" (docs/design/usability-1.md, 2): the line keeps its
/// height and the caller's column its width. Spoken "BPM unknown".
struct BPMText: View {
    enum Style: Sendable {
        case compact
        case prominent
        /// A song row's column: whole numbers ("99", not "98.7"), body size, `ink1`. Ragged decimals made
        /// the column look broken (desk 2026-11-17-whole-app, item 5); the Song page's tile keeps them.
        case row
        /// `.compact`, but whole: lists and labels that aren't the Song page's tile (Go to Song, an Idea's
        /// lookup, the sky's nameplate), so a song reads 99 there as it does in the Library (usability-2, 9).
        case compactWhole
    }

    let bpm: Double?
    var style: Style = .compact

    /// Increased on a selected row in the accent colour (the Mac's lists), where the number goes white with
    /// the key's code (docs/design/rows.md, "white code").
    @Environment(\.backgroundProminence) private var prominence

    init(_ bpm: Double?, style: Style = .compact) {
        self.bpm = bpm
        self.style = style
    }

    var body: some View {
        Group {
            switch style {
            case .compact:
                number
            case .compactWhole:
                Text(verbatim: bpm.map(Self.whole) ?? Self.blank)
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            case .row:
                Text(verbatim: bpm.map { $0.rounded().formatted(.number.precision(.fractionLength(0)).grouping(.never)) } ?? Self.blank)
                    .font(.body)
                    .monospacedDigit()
                    .foregroundStyle(prominence == .increased ? AnyShapeStyle(.white) : AnyShapeStyle(Color.ink1))
                    .lineLimit(1)
            case .prominent:
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    number.font(.title2.weight(.semibold))
                    if bpm != nil {
                        Text(.bpmUnit)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.ink2)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Self.accessibilityLabel(bpm)))
    }

    private var number: some View {
        Text(verbatim: bpm.map(Self.format) ?? Self.blank)
            .monospacedDigit()
            .foregroundStyle(.primary)
            .lineLimit(1)
    }

    /// No tempo: a no-break space, so the line keeps its height.
    static let blank = "\u{00A0}"

    /// Whole, for rows and cards: "116", not "116.1" (desk 2026-11-17-whole-app, item 5).
    static func whole(_ bpm: Double) -> String {
        bpm.rounded().formatted(.number.precision(.fractionLength(0)).grouping(.never))
    }

    static func format(_ bpm: Double) -> String {
        let whole = (bpm - bpm.rounded()).magnitude < 0.05
        return bpm.formatted(.number.precision(.fractionLength(whole ? 0 : 1)).grouping(.never))
    }

    /// "112 BPM", or "BPM unknown".
    static func accessibilityLabel(_ bpm: Double?) -> String {
        guard let bpm else { return String(localized: .bpmUnknown) }
        return String(localized: .bpmSpoken(format(bpm)))
    }
}

#if DEBUG
private struct BPMTextGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                BPMText(128)
                BPMText(127.5)
                BPMText(nil)
            }
            HStack(spacing: 24) {
                BPMText(124, style: .prominent)
                BPMText(nil, style: .prominent)
            }
        }
        .padding(20)
        .background(Color.nightNavy)
    }
}

#Preview("Dark") {
    BPMTextGallery().preferredColorScheme(.dark)
}

#Preview("Light") {
    BPMTextGallery().preferredColorScheme(.light)
}
#endif
