import Charts
import StarhopCore
import SwiftUI

/// The set page's flow chart (docs/design/m1-screens.md, Sets, "The flow chart"): the shape of an evening.
/// Energy is a line and points in the songs' key colours over a faint fill of the same, BPM a dashed grey line on its own scale, and each song's
/// key sits beneath its point. No axis numbers, no gridlines.
///
/// A self-contained card: `surface1`, radius 16, a hairline and 12pt padding, as wide as it's given and a
/// fixed height per device (148pt on iPhone, 180 on iPad, 168 on the Mac). The page supplies its own side
/// margins (16pt on iPhone, 20 on iPad and Mac) and, in a `List`, the row's insets and separator.
///
/// It draws nothing for fewer than two songs, and nothing when no song has an energy or a tempo to plot
/// (`SetFlow.isChartable`), so the page can mount it unconditionally. Songs missing a value are skipped:
/// the lines break there, and a song with no key has no badge. VoiceOver reads one element, "Set flow",
/// since each song's numbers are on its row. Its identifier is `set.flow`.
///
/// Locked (`onSeePlans`, the free plan's every set but its one: `PlanAllowance.showsFlowChart`), the same
/// card at the same height shows the set's own lines at 20% with no points, keys or legend, and over them
/// a line and See Plans (docs/design/plans-screen.md, The locked flow chart). Unlocked, the chart draws
/// in place with the standard motion. VoiceOver reads it as "Flow chart, with Starhop Pro", with See
/// Plans as its action; its identifier is `set.flow.locked`.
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
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme

    /// The card's width, for working out whether the badges fit.
    @State private var width: CGFloat = .infinity

    /// The room a small badge needs in its slot, with a little air; scales with the badge.
    @ScaledMetric(relativeTo: .caption2) private var badgeSlot: CGFloat = 36
    @ScaledMetric(relativeTo: .caption2) private var badgeHeight: CGFloat = 18

    private static let padding: CGFloat = 12
    private static let radius: CGFloat = 16
    /// The air between the lowest mark and the keys' row.
    private static let keyGap: CGFloat = 6
    /// The y range the plot shows, a little past 0 to 1 so a point on the lowest or highest value keeps its
    /// whole dot inside the plot. The energy fill runs down to the bottom of it.
    private static let yDomain: ClosedRange<Double> = -0.1...1.1
    /// The colour of the song at a position: its key's, or `ink3` without one.
    private func keyColor(at position: Int) -> Color {
        guard flow.slots.indices.contains(position), let key = flow.slots[position].key else { return .ink3 }
        return KeyPalette.color(key, scheme: colorScheme)
    }

    /// A run's line, left to right from each song's key colour into the next: the tree's line language
    /// (desk 2026-11-17-whole-app, item 7). A line's gradient spans its own series, so the stops are placed
    /// along the run, not the whole chart.
    private func energyLine(_ run: SetFlow.Run, opacity: Double = 1) -> LinearGradient {
        let first = Double(run.points.first?.position ?? 0)
        let span = max(Double(run.points.last?.position ?? 0) - first, 1)
        let stops = run.points.map { point in
            Gradient.Stop(color: keyColor(at: point.position).opacity(opacity), location: (Double(point.position) - first) / span)
        }
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }

    @WindowDevice private var device

    private var height: CGFloat {
        switch device {
        case .phone: 148
        case .pad: 180
        case .mac: 168
        }
    }

    /// Badges while the set is small enough for them, on iPhone 8 songs and on iPad and Mac 16; past that, a
    /// dot. At accessibility sizes the badges would outgrow their slots, so they're dots there too, and a
    /// narrow card (a split view) falls back to dots rather than let badges touch.
    private var showsBadges: Bool {
        guard !dynamicTypeSize.isAccessibilitySize else { return false }
        guard flow.count <= (device == .phone ? 8 : 16) else { return false }
        return (width - 2 * Self.padding) / CGFloat(max(flow.count, 1)) >= badgeSlot
    }

    /// One slot's width, for sizing the dots.
    private var slotWidth: CGFloat {
        (min(width, 4000) - 2 * Self.padding) / CGFloat(max(flow.count, 1))
    }

    private var dotSize: CGFloat {
        min(8, max(3, slotWidth - 3))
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
        .background(Color.surface1, in: .rect(cornerRadius: Self.radius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
                .strokeBorder(Color.hairline, lineWidth: 1)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .animation(animation, value: onSeePlans == nil)
    }

    private var open: some View {
        VStack(alignment: .leading, spacing: 6) {
            legend
            chart(marks: true)
        }
        .padding(Self.padding)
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
            Button(action: onSeePlans) {
                Label {
                    Text(.plansSee)
                } icon: {
                    Image(systemName: "chart.xyaxis.line")
                }
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
            }
            .buttonStyle(.secondary)
            .accessibilityIdentifier("set.flow.seePlans")
        }
        .padding(Self.padding)
        .frame(maxWidth: .infinity, minHeight: height)
        .background {
            VStack(alignment: .leading, spacing: 6) {
                legend.hidden()
                chart(marks: false)
            }
            .padding(Self.padding)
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
                    Capsule().fill(Color.ink1).frame(width: 10, height: 2)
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

    /// The lines, and with `marks` the points and keys too (the locked card draws only the lines).
    private func chart(marks: Bool) -> some View {
        Chart {
            ForEach(flow.energyRuns) { run in
                if run.points.count > 1 {
                    ForEach(run.points) { point in
                        AreaMark(
                            x: .value("Position", Double(point.position)),
                            yStart: .value("Base", Self.yDomain.lowerBound),
                            yEnd: .value("Energy", point.fraction),
                            series: .value("Run", "energy-area-\(run.id)")
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(energyLine(run, opacity: 0.1))
                    }
                    ForEach(run.points) { point in
                        LineMark(
                            x: .value("Position", Double(point.position)),
                            y: .value("Energy", point.fraction),
                            series: .value("Run", "energy-line-\(run.id)")
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(energyLine(run))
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
                        .lineStyle(StrokeStyle(lineWidth: 1, lineCap: .round, dash: [4, 3]))
                    }
                }
            }
            if marks {
                ForEach(flow.energyPoints) { point in
                    PointMark(x: .value("Position", Double(point.position)), y: .value("Energy", point.fraction))
                        .symbolSize(CGSize(width: 6, height: 6))
                        .foregroundStyle(keyColor(at: point.position))
                }
                ForEach(flow.tempoPoints) { point in
                    PointMark(x: .value("Position", Double(point.position)), y: .value("BPM", point.fraction))
                        .symbolSize(CGSize(width: 3, height: 3))
                        .foregroundStyle(Color.ink3)
                }
            }
        }
        .chartXScale(domain: flow.positionDomain)
        // The plot is the whole chart; the scale stops short of its bottom, which is the keys' row.
        .chartYScale(domain: Self.yDomain, range: .plotDimension(startPadding: keyRowHeight + Self.keyGap, endPadding: 0))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartOverlay { proxy in
            if marks { keys(proxy) }
        }
        .frame(maxHeight: .infinity)
        // The marks move with the standard motion when the set changes, and not at all with Reduce Motion
        // (this overrides a transaction a list's own insert or move brings with it).
        .animation(animation, value: flow)
    }

    // MARK: - Keys

    /// The height of the row the keys sit in: a small badge's, or a dot's.
    private var keyRowHeight: CGFloat {
        showsBadges ? badgeHeight : dotSize
    }

    /// Each song's key under its point, along the bottom of the plot: a small badge, or a dot in the key's
    /// colour. Placed from the chart's own x positions, so each sits exactly under its mark. A song with
    /// no key has none.
    private func keys(_ proxy: ChartProxy) -> some View {
        GeometryReader { geometry in
            if let plotFrame = proxy.plotFrame {
                let plot = geometry[plotFrame]
                ForEach(flow.keyedSlots) { slot in
                    if let key = slot.key, let x = proxy.position(forX: Double(slot.position)) {
                        keyMark(key)
                            .position(x: plot.minX + x, y: plot.maxY - keyRowHeight / 2)
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func keyMark(_ key: MusicalKey) -> some View {
        if showsBadges {
            KeyBadge(key, size: .small)
        } else {
            Circle()
                .fill(KeyPalette.color(key, scheme: colorScheme))
                .frame(width: dotSize, height: dotSize)
        }
    }
}

// MARK: - Legend pieces

private struct LegendEntry<Mark: View>: View {
    let label: Text
    @ViewBuilder let mark: Mark

    var body: some View {
        HStack(spacing: 4) {
            mark
            label
                .font(.caption2)
                .foregroundStyle(Color.ink2)
        }
    }
}

/// The BPM line's sample: 10pt, 1.5pt, dashed [4, 3] like the line itself.
private struct LegendDash: View {
    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 1))
            path.addLine(to: CGPoint(x: 10, y: 1))
        }
        .stroke(Color.ink3, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        .frame(width: 10, height: 2)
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
