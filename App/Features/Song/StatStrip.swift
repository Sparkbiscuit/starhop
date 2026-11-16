import StarhopCore
import SwiftUI

/// Song's numbers (docs/design/m0-screens.md, Song, 3): one `surface1` tile, four columns with hairline
/// dividers. Key (the large badge over "D major"), BPM, Energy (the number and the meter) and Length
/// (m:ss), each with where it came from beneath ("Estimate", "From your backup"). Two by two at
/// accessibility sizes. Never glass: it's content, not a control.
struct StatStrip: View {
    let song: Song

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var valueHeight: CGFloat = 30

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                    GridRow {
                        key
                        VerticalHairline()
                        bpm
                    }
                    GridRow {
                        Rectangle().fill(Color.hairline).frame(height: 1).gridCellColumns(3)
                            .padding(.vertical, 12)
                    }
                    GridRow {
                        energy
                        VerticalHairline()
                        length
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    key
                    VerticalHairline()
                    bpm
                    VerticalHairline()
                    energy
                    VerticalHairline()
                    length
                }
                // Ideal heights first, so the hairlines run the strip's full height and no further.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
        .background(Color.surface1, in: .rect(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.hairline, lineWidth: 1)
        }
    }

    // MARK: - Columns

    private var key: some View {
        let key = song.effectiveKey
        return StatColumn(
            caption: key.map { Text(verbatim: KeyName.long($0)) } ?? Text(.statKey),
            captionIsValue: key != nil,
            source: StatSource.of(song.keyOverride != nil ? .user : song.key?.source),
            spoken: KeyName.accessibilityLabel(key),
            valueHeight: valueHeight
        ) {
            KeyBadge(key, size: .large)
        }
    }

    private var bpm: some View {
        let bpm = song.effectiveBPM
        return StatColumn(
            caption: Text(.bpmUnit),
            source: StatSource.of(song.bpmOverride != nil ? .user : song.bpm?.source),
            spoken: BPMText.accessibilityLabel(bpm),
            valueHeight: valueHeight
        ) {
            BPMText(bpm)
                .font(.title2.weight(.semibold))
        }
    }

    private var energy: some View {
        let energy = song.effectiveEnergy
        return StatColumn(
            caption: Text(.statEnergy),
            source: StatSource.of(song.energyOverride != nil ? .user : song.energy?.source),
            spoken: EnergyMeter.accessibilityLabel(energy),
            valueHeight: valueHeight
        ) {
            HStack(alignment: .lastTextBaseline, spacing: 6) {
                Text(verbatim: energy.map(String.init) ?? "?")
                    .font(.title2.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(energy == nil ? AnyShapeStyle(.ink2) : AnyShapeStyle(.primary))
                EnergyMeter(energy)
                    // A graphic, not text: it stops growing at the largest standard size, so the number
                    // beside it still fits at accessibility sizes.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    // Flattened: in an inspector (iPad and Mac) the meter's filled bars otherwise draw as
                    // dim as the empty ones.
                    .drawingGroup()
                    .alignmentGuide(.lastTextBaseline) { $0[.bottom] - 3 }
            }
        }
    }

    private var length: some View {
        let duration = song.durationMs.flatMap { $0 > 0 ? Duration.seconds($0 / 1000) : nil }
        return StatColumn(
            caption: Text(.statLength),
            source: duration == nil || song.appleMusicId == nil ? nil : .statSourceAppleMusic,
            spoken: duration.map { String(localized: .statSpokenLength($0.formatted(.units(allowed: [.minutes, .seconds], width: .wide)))) }
                ?? String(localized: .statLength),
            valueHeight: valueHeight
        ) {
            Text(verbatim: duration?.formatted(.time(pattern: .minuteSecond)) ?? "?")
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(duration == nil ? AnyShapeStyle(.ink2) : AnyShapeStyle(.primary))
                .lineLimit(1)
        }
    }
}

/// One column: the value, what it is, and where it came from.
private struct StatColumn<Value: View>: View {
    let caption: Text
    /// True when the caption is itself a fact ("D major"), so it's primary, not secondary.
    var captionIsValue = false
    let source: LocalizedStringResource?
    let spoken: String
    let valueHeight: CGFloat
    @ViewBuilder let value: Value

    var body: some View {
        VStack(spacing: 4) {
            value
                .frame(height: valueHeight)
            caption
                .font(.footnote.weight(.medium))
                .foregroundStyle(captionIsValue ? AnyShapeStyle(.primary) : AnyShapeStyle(.ink2))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let source {
                Text(source)
                    .font(.caption2)
                    .foregroundStyle(.ink2)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
    }

    private var spokenLabel: Text {
        guard let source else { return Text(verbatim: spoken) }
        return Text(verbatim: spoken + ". " + String(localized: source))
    }
}

private struct VerticalHairline: View {
    var body: some View {
        Rectangle()
            .fill(Color.hairline)
            .frame(width: 1)
            .frame(maxHeight: .infinity)
            .padding(.vertical, 2)
    }
}

/// Where a stat came from, as the strip words it (docs/design/m0-screens.md, States: "Estimate" and
/// "From your backup"; the rest follow docs/spec/bpm-key.md's ladder).
enum StatSource {
    static func of(_ source: ValueSource?) -> LocalizedStringResource? {
        source.map(resource)
    }

    static func resource(_ source: ValueSource) -> LocalizedStringResource {
        switch source {
        case .user: .statSourceYou
        case .djay, .rekordbox, .mixedInKey, .traktor, .serato, .engineDJ: .statSourceDjApp
        case .community: .statSourceCommunity
        case .fullTrackAnalysis, .fileTags, .musicApp: .statSourceFiles
        case .web: .statSourceBackup
        case .getSongBPM: .statSourceLookup
        case .previewEstimate: .statSourceEstimate
        }
    }
}
