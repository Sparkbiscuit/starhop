import Charts
import StarhopCore
import SwiftUI

/// The set page's flow chart (docs/design/rows.md, 2): the shape of an evening, on the night with no card,
/// border or padding box. Its legend is two words with their line samples (Energy solid `ink1`, BPM dashed
/// `ink3`), then the lines: energy solid in `ink1`, BPM dashed in `ink3` on its own scale. Under them, one
/// star per song in its key colour, in set order. No axis numbers, no gridlines, no points.
///
/// As wide as it's given and a fixed height per device (148pt on iPhone, 180 on iPad, 168 on the Mac). The
/// page supplies its side margins (16pt on iPhone, 20 on iPad and Mac) and, in a `List`, the row's insets
/// and separator.
///
/// It draws nothing for fewer than two songs, and nothing when no song has an energy or a tempo to plot
/// (`SetFlow.isChartable`), so the page can mount it unconditionally. Songs missing a value are skipped:
/// the lines break there, and a song with no key has no star. VoiceOver reads one element, "Set flow",
/// since each song's numbers are on its row. Its identifier is `set.flow`.
///
/// Locked (`onSeePlans`, the free plan's every set but its one: `PlanAllowance.showsFlowChart`), the same
/// height shows the set's own lines at 20% with no stars or legend, and over them a line and See Plans
/// (docs/design/plans-screen.md, The locked flow chart). Unlocked, the chart draws in place with the
/// standard motion. VoiceOver reads it as "Flow chart, with Starhop Pro", with See Plans as its action;
/// its identifier is `set.flow.locked`.
struct SetFlowChart: View {
    let songs: [Song]
    var onSeePlans: (() -> Void)? = nil

    var body: some View {
        let flow = SetFlow(songs: songs)
        if flow.isChartable {
            FlowCard(flow: flow, onSeePlans: onSeePlans)
        }
    }
}

// MARK: - The card

private struct FlowCard: View {
    let flow: SetFlow
    /// Set while the chart is locked on the free plan: what See Plans does.
    let onSeePlans: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    /// The chart's width, for sizing the stars.
    @State private var width: CGFloat = .infinity

    /// The air between the lowest line and the stars' row.
    private static let starGap: CGFloat = 8
    /// The y range the plot shows, a little past 0 to 1 so a line on the lowest or highest value keeps its
    /// whole stroke inside the plot.
    private static let yDomain: ClosedRange<Double> = -0.05...1.05

    @WindowDevice private var device

    private var height: CGFloat {
        switch device {
        case .phone: 148
        case .pad: 180
        case .mac: 168
        }
    }

    /// One slot's width, for sizing the stars.
    private var slotWidth: CGFloat {
        min(width, 4000) / CGFloat(max(flow.count, 1))
    }

    /// A star: 7pt, smaller when a long set leaves less room per song, never under 3.
    private var starSize: CGFloat {
        min(7, max(3, slotWidth - 3))
    }

    private var animation: Animation? {
        reduceMotion ? nil : Motion.standard.animation(reduceMotion: false)
    }

    var body: some View {
        Group {
            if let onSeePlans {
                locked(onSeePlans)
            } else {
                open
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .animation(animation, value: onSeePlans == nil)
    }

    private var open: some View {
        VStack(alignment: .leading, spacing: 8) {
            legend
            chart(marks: true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(.flowSpoken))
        .accessibilityIdentifier("set.flow")
    }

    // MARK: - Locked

    /// The line and See Plans, centred over the set's lines at 20%. At the chart's own height, or taller
    /// when large type needs the room, so the line never clips.
    private func locked(_ onSeePlans: @escaping () -> Void) -> some View {
        VStack(spacing: 12) {
            Text(.plansLockedFlowChart)
                .font(.subheadline)
                .foregroundStyle(Color.ink1)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // The system's glass button with a gold glyph and ink1 words (2026-11-29; a hand-filled surface2
            // capsule until then): the native iOS 26 and macOS 26 control, not a template pill (art-bar.md 16),
            // and not a gold fill, which the set page keeps for its own.
            Button(action: onSeePlans) {
                Label {
                    Text(.plansSee)
                        .foregroundStyle(Color.ink1)
                } icon: {
                    Image(systemName: "chart.xyaxis.line")
                }
                .labelStyle(GoldGlyphLabelStyle())
                .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .accessibilityIdentifier("set.flow.seePlans")
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: height)
        .background {
            VStack(alignment: .leading, spacing: 8) {
                legend.hidden()
                chart(marks: false)
            }
            .opacity(0.2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(.plansLockedFlowChartSpoken))
        .accessibilityAction { onSeePlans() }
        .accessibilityAction(named: Text(.plansSee), onSeePlans)
        .accessibilityIdentifier("set.flow.locked")
    }

    // MARK: - Legend

    /// Top leading: a short solid line and "Energy", a short dashed line and "BPM". Only what's drawn.
    private var legend: some View {
        HStack(spacing: 14) {
            if flow.hasEnergy {
                LegendEntry(label: Text(.flowLegendEnergy)) {
                    Capsule().fill(Color.ink1).frame(width: 14, height: 2)
                }
            }
            if flow.hasTempo {
                LegendEntry(label: Text(.flowLegendBpm)) {
                    LegendDash()
                }
            }
        }
        .lineLimit(1)
    }

    // MARK: - Chart

    /// The x scale: the first song at the leading edge and the last at the trailing one, inset by half a star
    /// so each star is whole.
    private var positions: ClosedRange<Double> {
        0...Double(max(flow.count - 1, 1))
    }

    /// The two lines, and with `marks` the stars too (the locked chart draws only the lines).
    private func chart(marks: Bool) -> some View {
        Chart {
            ForEach(flow.energyRuns) { run in
                if run.points.count > 1 {
                    ForEach(run.points) { point in
                        LineMark(
                            x: .value("Position", Double(point.position)),
                            y: .value("Energy", point.fraction),
                            series: .value("Run", "energy-line-\(run.id)")
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Color.ink1)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                }
            }
            ForEach(flow.tempoRuns) { run in
                if run.points.count > 1 {
                    ForEach(run.points) { point in
                        LineMark(
                            x: .value("Position", Double(point.position)),
                            y: .value("BPM", point.fraction),
                            series: .value("Run", "tempo-line-\(run.id)")
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(Color.ink3)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [4, 4]))
                    }
                }
            }
        }
        .chartXScale(domain: positions, range: .plotDimension(startPadding: starSize / 2, endPadding: starSize / 2))
        // The plot is the whole chart; the scale stops short of its bottom, which is the stars' row.
        .chartYScale(domain: Self.yDomain, range: .plotDimension(startPadding: starSize + Self.starGap, endPadding: 0))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartOverlay { proxy in
            if marks { stars(proxy) }
        }
        .frame(maxHeight: .infinity)
        // The lines move with the standard motion when the set changes, and not at all with Reduce Motion
        // (this overrides a transaction a list's own insert or move brings with it).
        .animation(animation, value: flow)
    }

    // MARK: - Stars

    /// Each song's star in its key colour, in set order along the bottom of the plot, placed from the chart's
    /// own x positions so each sits exactly under its song's place on the lines. A song with no key has none.
    private func stars(_ proxy: ChartProxy) -> some View {
        GeometryReader { geometry in
            if let plotFrame = proxy.plotFrame {
                let plot = geometry[plotFrame]
                ForEach(flow.keyedSlots) { slot in
                    if let key = slot.key, let x = proxy.position(forX: Double(slot.position)) {
                        Circle()
                            .fill(KeyPalette.color(key, scheme: colorScheme))
                            .frame(width: starSize, height: starSize)
                            .position(x: plot.minX + x, y: plot.maxY - starSize / 2)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Legend pieces

private struct LegendEntry<Mark: View>: View {
    let label: Text
    @ViewBuilder let mark: Mark

    var body: some View {
        HStack(spacing: 5) {
            mark
            label
                .font(.caption)
                .foregroundStyle(Color.ink2)
        }
    }
}

/// The BPM line's sample: 14pt, 1.5pt, dashed [4, 4] like the line itself.
private struct LegendDash: View {
    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 1))
            path.addLine(to: CGPoint(x: 14, y: 1))
        }
        .stroke(Color.ink3, style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
        .frame(width: 14, height: 2)
    }
}

#if DEBUG
import Foundation

/// Made-up songs for the previews: Friday Late's five, and the odd ones (a missing energy, tempo or key).
private enum FlowSamples {
    private static let date = Date(timeIntervalSince1970: 1_794_774_120)

    static func song(_ title: String, key: Int? = nil, mode: MusicalKey.Mode = .minor, bpm: Double? = nil, energy: Int? = nil) -> Song {
        Song(
            id: "am:flow-\(title)",
            title: title,
            artist: "Artist",
            bpm: bpm.map { ResolvedValue(value: $0, source: .previewEstimate, confidence: 0.8, date: date) },
            key: key.map { ResolvedValue(value: MusicalKey(tonic: $0, mode: mode), source: .previewEstimate, confidence: 0.6, date: date) },
            energy: energy.map { ResolvedValue(value: $0, source: .previewEstimate, confidence: 0.5, date: date) },
            addedAt: date
        )
    }

    /// Five songs, all three values each.
    static let fridayLate = [
        song("One", key: 6, mode: .major, bpm: 126, energy: 6),
        song("Two", key: 1, mode: .major, bpm: 112, energy: 4),
        song("Three", key: 6, mode: .major, bpm: 115, energy: 8),
        song("Four", key: 9, mode: .minor, bpm: 124, energy: 7),
        song("Five", key: 8, mode: .minor, bpm: 136, energy: 9),
    ]

    static let two = [
        song("One", key: 9, bpm: 122, energy: 5),
        song("Two", key: 4, bpm: 126, energy: 7),
    ]

    /// Gaps: no energy on the third, no tempo on the fourth, no key on the second, nothing but a key on the
    /// sixth.
    static let gaps = [
        song("One", key: 9, bpm: 120, energy: 4),
        song("Two", bpm: 123, energy: 5),
        song("Three", key: 4, bpm: 125),
        song("Four", key: 2, energy: 8),
        song("Five", key: 7, mode: .major, bpm: 128, energy: 7),
        song("Six", key: 0, mode: .major),
        song("Seven", key: 5, bpm: 130, energy: 9),
    ]

    /// A long evening: 30 songs.
    static let thirty: [Song] = (0..<30).map { index in
        song(
            "S\(index)",
            key: (index * 7) % 12,
            mode: index % 3 == 0 ? .major : .minor,
            bpm: 118 + Double((index * 5) % 22),
            energy: 3 + (index * 3) % 7
        )
    }
}

private struct FlowChartGallery: View {
    var night = true

    var body: some View {
        VStack(spacing: 16) {
            SetFlowChart(songs: FlowSamples.fridayLate)
            SetFlowChart(songs: FlowSamples.two)
            SetFlowChart(songs: FlowSamples.gaps)
            SetFlowChart(songs: FlowSamples.thirty)
            // The free plan's locked card.
            SetFlowChart(songs: FlowSamples.fridayLate, onSeePlans: {})
            // One song and no songs draw nothing.
            SetFlowChart(songs: Array(FlowSamples.fridayLate.prefix(1)))
            SetFlowChart(songs: [])
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(night ? Color.nightNavy : Color.clear)
    }
}

#Preview("Dark") {
    ScrollView { FlowChartGallery() }
        .background(Color.nightNavy)
        .preferredColorScheme(.dark)
}

#Preview("Light") {
    ScrollView { FlowChartGallery(night: false) }
        .preferredColorScheme(.light)
}

#Preview("Accessibility 5") {
    ScrollView { FlowChartGallery() }
        .background(Color.nightNavy)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility5)
}
#endif
