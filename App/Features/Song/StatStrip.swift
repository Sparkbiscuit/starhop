import StarhopAnalysis
import StarhopCore
import StarhopStore
import SwiftUI

/// Song's numbers (docs/design/rows.md, 4): four columns on the night, with no tile and no dividers. Each is
/// its value at 26pt (the key as its code in its colour; BPM, the energy number and the length semibold
/// with aligned digits in `ink1`, the energy's bars beside its number), what it is under it in 13pt `ink2`
/// ("D major", "BPM", "Energy", "Length"), and where it came from, where it says, in 11pt `ink2`
/// ("Estimate", "From your backup", or "Apple Music" under a length recorded as Apple's). An unknown key, BPM
/// or length is an en dash in `ink3` (`StatUnknown`). Two by two at accessibility sizes. Never glass: it's
/// content, not a control.
///
/// One line under the strip says what's happening to the song's values, its words swapping in place so the
/// strip never moves (docs/design/analyzer-states.md, On a song). The first that applies wins:
/// - the song's music file couldn't be found (with Locate File…), couldn't be read (with Read Again), is
///   copy-protected, or is over 15 minutes: always, whatever the columns show;
/// - its file was read but has no steady beat: while it has no BPM;
/// - its preview was read but had no steady beat, so the BPM was held back (about 2% of previews): while it
///   has no BPM, with Tap Tempo… to set one;
/// - its file is still in iCloud, or waits for Low Power Mode or the heat: while a value is missing;
/// - "Reading BPM and key…" while a value is missing and its preview or file is on the way;
/// - "No preview or music file to read BPM and key from" while it has no BPM or key, no preview, no file, and
///   nothing on the way (a song from notes Apple Music didn't have), so the blank columns say why;
/// - "Read from the whole file" when all three values came from its file, "All estimates from the preview"
///   when all three are estimates. Then the columns leave their own source words out.
struct StatStrip: View {
    let song: Song

    @Environment(LibraryActions.self) private var actions
    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app: AppModel?
    @Environment(PreviewAnalysisQueue.self) private var analysis
    @Environment(CatalogBackfillQueue.self) private var backfill
    @Environment(FullTrackQueue.self) private var fileReading: FullTrackQueue?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The sample sky's songs are made up (docs/design/sample-sky.md): no source line says where their values came
    /// from ("From your backup" isn't true of them, nor "your"). The subtitle already says whose sky it is.
    @Environment(\.isSampleSky) private var isSampleSky
    @State private var isTapping = false
    @ScaledMetric(relativeTo: .title) private var valueHeight: CGFloat = 32
    @ScaledMetric(relativeTo: .title) private var valueSize: CGFloat = 26

    /// The line under the strip.
    private enum Line: Hashable {
        /// 6 to 11: the file's own words.
        case file(LocalFileState)
        /// 1, paused: Low Power Mode (`lowPower`) or the heat.
        case paused(lowPower: Bool)
        /// The preview was read for a tempo and had no steady beat (`Song.previewReadWithoutTempo`).
        case noBeatInPreview
        /// Nothing to read the BPM or key from: no preview and no music file.
        case nothingToRead
        case reading
        case wholeFile
        case estimates
        /// Key, BPM and energy from one other source ("From your DJ app"): said once under the strip.
        case shared(ValueSource)
    }

    private var line: Line? {
        if isSampleSky { return nil }
        let missing = song.effectiveBPM == nil || song.effectiveKey == nil || song.effectiveEnergy == nil
        if let state = fileReading?.fileState(for: song) {
            switch state {
            case .notFound, .damaged, .protected, .tooLong:
                return .file(state)
            case .noTempo where song.effectiveBPM == nil:
                return .file(.noTempo)
            case .inCloud where missing:
                return .file(.inCloud)
            case .waiting where missing, .reading where missing:
                switch fileReading?.pause {
                case .lowPower?: return .paused(lowPower: true)
                case .hot?: return .paused(lowPower: false)
                case .background?, nil: return .reading
                }
            default:
                break
            }
        }
        // Looked for and held back, not still to come: a blank BPM that says why.
        if song.effectiveBPM == nil, song.previewReadWithoutTempo(since: Analyzer.versions.bpm) {
            return .noBeatInPreview
        }
        if missing, analysis.isPending(song.id) || backfill.isPending(song.id) { return .reading }
        if song.effectiveBPM == nil || song.effectiveKey == nil, (song.previewURL ?? "").isEmpty,
           fileReading?.fileState(for: song) == nil {
            return .nothingToRead
        }
        if allWholeFile { return .wholeFile }
        if allEstimates { return .estimates }
        if let shared = sharedSource { return .shared(shared) }
        return nil
    }

    /// The one source key, BPM and energy all came from, when they agree by the strip's words (djay and
    /// rekordbox are both "From your DJ app"). Three columns saying "From your DJ app" each was the same
    /// news three times (Nick pass, 504 dry run).
    private var sharedSource: ValueSource? {
        guard song.keyOverride == nil, song.bpmOverride == nil, song.energyOverride == nil,
              let key = song.key?.source, let bpm = song.bpm?.source, let energy = song.energy?.source
        else { return nil }
        let words = Set([key, bpm, energy].map { StatSource.resource($0).key })
        return words.count == 1 ? key : nil
    }

    /// Key, BPM and energy all estimated from the preview: say so once under the strip instead of three
    /// times (desk 2026-11-17-whole-app, item 14). Per-column sources come back as soon as one differs.
    private var allEstimates: Bool {
        song.keyOverride == nil && song.bpmOverride == nil && song.energyOverride == nil
            && song.key?.source == .previewEstimate && song.bpm?.source == .previewEstimate
            && song.energy?.source == .previewEstimate
    }

    /// Key, BPM and energy all read from the song's whole music file: said once under the strip, as the
    /// estimates are.
    private var allWholeFile: Bool {
        song.keyOverride == nil && song.bpmOverride == nil && song.energyOverride == nil
            && song.key?.source == .fullTrackAnalysis && song.bpm?.source == .fullTrackAnalysis
            && song.energy?.source == .fullTrackAnalysis
    }

    /// A column's source line, or none when the line under the strip says it for all three.
    private func tileSource(_ source: LocalizedStringResource?) -> LocalizedStringResource? {
        if isSampleSky { return nil }
        let line = line
        switch line {
        case .estimates, .wholeFile, .shared: return nil
        // A file's own line takes the strip's line; a shared source is still said once, above it.
        default: return sharedSource == nil ? source : nil
        }
    }

    var body: some View {
        let line = line
        VStack(alignment: .leading, spacing: 6) {
            strip
            // A missing or unreadable file's line below doesn't hide where the values came from: Lost
            // Harbour's said "From your DJ app" on each column again.
            if case .file = line, let shared = sharedSource {
                caption(StatSource.resource(shared), id: "stat.shared")
            }
            // One line under the strip, its words swapping in place as the values arrive.
            Group {
                switch line {
                case let .file(state):
                    if let words = FileStateWords.line(state) {
                        let action = FileActions.available(for: song, files: fileReading)
                        StatFileLine(words: words, action: action, id: "stat.file") {
                            if let action, let fileReading {
                                FileActions.perform(action, on: song, files: fileReading, library: library, app: app)
                            }
                        }
                    }
                case let .paused(lowPower):
                    StatFileLine(words: lowPower ? .filePausedLowPower : .filePausedHot, id: "stat.paused")
                case .noBeatInPreview:
                    StatFileLine(
                        words: .statNoTempoPreview, id: "stat.noTempo", linkWords: .tapTempoMenu, linkID: "stat.noTempo.tap"
                    ) {
                        isTapping = true
                    }
                case .nothingToRead:
                    StatFileLine(words: nothingToReadWords, id: "stat.nothingToRead")
                case .reading:
                    caption(.statReading, id: "stat.reading")
                case .estimates:
                    caption(.songStatsAllEstimates, id: "stat.allEstimates")
                case .wholeFile:
                    caption(.songStatsAllWholeFile, id: "stat.wholeFile")
                case let .shared(source):
                    caption(StatSource.resource(source), id: "stat.shared")
                case nil:
                    EmptyView()
                }
            }
            .padding(.top, 8)
            .transition(.opacity)
            .id(line)
        }
        .animation(Motion.standard.animation(reduceMotion: reduceMotion), value: line)
    }

    /// The columns are menus: tapped on iPhone and iPad, clicked on the Mac.
    private var nothingToReadWords: LocalizedStringResource {
        #if os(macOS)
        .statNothingToReadClick
        #else
        .statNothingToRead
        #endif
    }

    private func caption(_ words: LocalizedStringResource, id: String) -> some View {
        Text(words)
            .font(.caption)
            .foregroundStyle(.ink2)
            .accessibilityIdentifier(id)
    }

    /// The four columns, grouped by space alone: no tile, no hairlines (rows.md, 4).
    private var strip: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                Grid(alignment: .top, horizontalSpacing: 0, verticalSpacing: 20) {
                    GridRow {
                        key
                        bpm
                    }
                    GridRow {
                        energy
                        length
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(alignment: .top, spacing: 0) {
                    key
                    bpm
                    energy
                    length
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Columns

    /// Key, BPM and Energy are menus: a tap corrects them (Nick, 2026-11-17: the energy can be a few points
    /// off). A correction is an override the estimate never replaces, and Use the Estimate clears it.
    private var key: some View {
        Menu {
            Picker(selection: keyChoice) {
                ForEach(CamelotKey.all, id: \.self) { camelot in
                    let musical = Camelot.fromCamelot(camelot)
                    Text(verbatim: camelot.code + "  " + KeyName.long(musical))
                        // "2B, F sharp major", sharps and flats as words.
                        .accessibilityLabel(Text(verbatim: KeyName.accessibilityLabel(musical)))
                        .tag(Optional(musical))
                }
            } label: {
                Text(.statKey)
            }
            .pickerStyle(.inline)
            if song.keyOverride != nil {
                Divider()
                Button { actions.correctSong(song.id) { $0.keyOverride = nil } } label: { Text(.statUseEstimate) }
            }
        } label: {
            keyColumn
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityHint(Text(.statCorrectHint))
        // Voice Control: the code the badge shows ("tap 10B"), or Key.
        .accessibilityInputLabels((song.effectiveKey.map { [Text(verbatim: KeyName.code($0))] } ?? []) + [Text(.statKey)])
        .accessibilityIdentifier("stat.key")
    }

    private var keyChoice: Binding<MusicalKey?> {
        Binding(
            get: { song.effectiveKey },
            set: { key in actions.correctSong(song.id) { $0.keyOverride = key } }
        )
    }

    private var bpm: some View {
        Menu {
            if let value = song.effectiveBPM {
                Button {
                    actions.correctSong(song.id) { $0.bpmOverride = (value * 2).rounded(toPlaces: 1) }
                } label: {
                    Text(.statBpmDouble(BPMText.format(value * 2)))
                }
                Button {
                    actions.correctSong(song.id) { $0.bpmOverride = (value / 2).rounded(toPlaces: 1) }
                } label: {
                    Text(.statBpmHalve(BPMText.format(value / 2)))
                }
            }
            Button { isTapping = true } label: {
                Label { Text(.tapTempoMenu) } icon: { Image(systemName: "hand.tap") }
            }
            if song.bpmOverride != nil {
                Divider()
                Button { actions.correctSong(song.id) { $0.bpmOverride = nil } } label: { Text(.statUseEstimate) }
            }
        } label: {
            bpmColumn
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityHint(Text(.statCorrectHint))
        .accessibilityIdentifier("stat.bpm")
        .sheet(isPresented: $isTapping) { TapTempoSheet(song: song).preferredColorScheme(.dark) }
    }

    private var energy: some View {
        Menu {
            Picker(selection: energyChoice) {
                ForEach((1...10).reversed(), id: \.self) { level in
                    Text(verbatim: String(level)).tag(Optional(level))
                }
            } label: {
                Text(.statEnergy)
            }
            .pickerStyle(.inline)
            if song.energyOverride != nil {
                Divider()
                Button { actions.correctSong(song.id) { $0.energyOverride = nil } } label: { Text(.statUseEstimate) }
            }
        } label: {
            energyColumn
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityHint(Text(.statCorrectHint))
        // "Energy 6 of 10" to VoiceOver; the word the column shows to Voice Control.
        .accessibilityInputLabels([Text(.statEnergy)])
        .accessibilityIdentifier("stat.energy")
    }

    private var energyChoice: Binding<Int?> {
        Binding(
            get: { song.effectiveEnergy },
            set: { level in actions.correctSong(song.id) { $0.energyOverride = level } }
        )
    }

    private var keyColumn: some View {
        let key = song.effectiveKey
        return StatColumn(
            // The badge's code is the key; the name under it is the quiet other notation, as the columns'
            // other captions are ("8A" over "A minor"; Nick's call left to us, 2026-11-24).
            caption: key.map { Text(verbatim: KeyName.long($0)) } ?? Text(.statKey),
            source: tileSource(StatSource.of(song.keyOverride != nil ? .user : song.key?.source)),
            spoken: KeyName.accessibilityLabel(key),
            valueHeight: valueHeight
        ) {
            // While the key is being found, the badge's spinner holds its place.
            if key != nil || KeyFinding.isWaiting(song.id, analysis: analysis, backfill: backfill) {
                KeyBadge(key, size: .stat, songID: song.id)
            } else {
                StatUnknown(size: valueSize)
            }
        }
    }

    private var bpmColumn: some View {
        let bpm = song.effectiveBPM
        return StatColumn(
            caption: Text(.bpmUnit),
            source: tileSource(StatSource.of(song.bpmOverride != nil ? .user : song.bpm?.source)),
            spoken: BPMText.accessibilityLabel(bpm),
            valueHeight: valueHeight
        ) {
            if bpm != nil {
                BPMText(bpm)
                    .font(.system(size: valueSize, weight: .semibold))
            } else {
                StatUnknown(size: valueSize)
            }
        }
    }

    private var energyColumn: some View {
        let energy = song.effectiveEnergy
        return StatColumn(
            caption: Text(.statEnergy),
            source: tileSource(StatSource.of(song.energyOverride != nil ? .user : song.energy?.source)),
            spoken: EnergyMeter.accessibilityLabel(energy),
            valueHeight: valueHeight
        ) {
            EnergyValue(energy: energy, size: valueSize)
        }
    }

    private var length: some View {
        let duration = song.durationMs.flatMap { $0 > 0 ? Duration.seconds($0 / 1000) : nil }
        return StatColumn(
            caption: Text(.statLength),
            source: isSampleSky ? nil : LengthCredit(song).map(StatSource.resource),
            spoken: duration.map { String(localized: .statSpokenLength($0.formatted(.units(allowed: [.minutes, .seconds], width: .wide)))) }
                ?? String(localized: .statLengthUnknown),
            valueHeight: valueHeight
        ) {
            if let duration {
                Text(verbatim: duration.formatted(.time(pattern: .minuteSecond)))
                    .font(.system(size: valueSize, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            } else {
                StatUnknown(size: valueSize)
            }
        }
    }
}

/// An unknown key, BPM or length: an en dash at the value's size in `ink3` (large text, so 3:1 is enough;
/// `ink2` with Increase Contrast), never a "?" (docs/design/usability-1.md, 2) and never nothing over its
/// label, which read as broken (rows.md, the rows gate's polish 2). The column says "Key unknown", "BPM
/// unknown" or "Length unknown" to VoiceOver. Energy keeps its empty bars, which already read as none. The
/// transition editor's strip (`TransitionFacts`) uses it for a change with nothing to compare.
struct StatUnknown: View {
    let size: CGFloat

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Text(verbatim: "\u{2013}")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(contrast == .increased ? Color.ink2 : Color.ink3)
            .lineLimit(1)
            .accessibilityHidden(true)
    }
}

/// Energy's value: the number, then the meter. Where the column is too narrow for both at full size (the
/// inspector, 320 to 360pt wide) the meter shrinks, to 60% at the least, and sits 4pt from the number, so
/// it always ends at least 10pt short of the next column. The phone's strip has room for it whole.
private struct EnergyValue: View {
    let energy: Int?
    /// The number's size: the strip's values', 26pt scaled.
    let size: CGFloat

    @State private var available: CGFloat = .infinity
    @State private var numberWidth: CGFloat = 0
    @State private var meterSize: CGSize = .zero

    private static let gap: CGFloat = 6
    private static let tightGap: CGFloat = 4
    /// Kept clear on each side, inside the column's own 6pt padding.
    private static let clearance: CGFloat = 4
    private static let smallestScale: CGFloat = 0.6

    private var room: CGFloat {
        available - 2 * Self.clearance
    }

    private var fitsWhole: Bool {
        meterSize.width == 0 || numberWidth + Self.gap + meterSize.width <= room
    }

    private var scale: CGFloat {
        guard !fitsWhole else { return 1 }
        return min(1, max(Self.smallestScale, (room - numberWidth - Self.tightGap) / meterSize.width))
    }

    var body: some View {
        let scale = scale
        HStack(alignment: .lastTextBaseline, spacing: fitsWhole ? Self.gap : Self.tightGap) {
            Text(verbatim: energy.map(String.init) ?? " ")
                .font(.system(size: size, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(energy == nil ? AnyShapeStyle(.ink2) : AnyShapeStyle(.primary))
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { numberWidth = $0 }
            EnergyMeter(energy)
                // A graphic, not text: it stops growing at the largest standard size, so the number
                // beside it still fits at accessibility sizes.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .fixedSize()
                .onGeometryChange(for: CGSize.self) { $0.size } action: { meterSize = $0 }
                .scaleEffect(scale, anchor: .bottomLeading)
                .frame(
                    width: meterSize.width > 0 ? meterSize.width * scale : nil,
                    height: meterSize.height > 0 ? meterSize.height * scale : nil,
                    alignment: .bottomLeading
                )
                // Flattened: in an inspector (iPad and Mac) the meter's filled bars otherwise draw as
                // dim as the empty ones.
                .drawingGroup()
                .alignmentGuide(.lastTextBaseline) { $0[.bottom] - 3 * scale }
        }
        // The column's share of the strip, whatever the meter needs, so the measure never feeds back.
        .frame(minWidth: 0, maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
    }
}

/// One column: the value, what it is, and where it came from. The transition editor's strip
/// (`TransitionFacts`) is built of the same columns.
struct StatColumn<Value: View>: View {
    let caption: Text
    let source: LocalizedStringResource?
    let spoken: String
    let valueHeight: CGFloat
    @ViewBuilder let value: Value

    var body: some View {
        VStack(spacing: 3) {
            value
                .frame(height: valueHeight)
            caption
                .font(.footnote)
                .foregroundStyle(.ink2)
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

/// Where a stat came from, as the strip words it (docs/design/m0-screens.md, Stat sources: "Estimate",
/// "From your backup" and "Apple Music"; the rest follow docs/spec/bpm-key.md's ladder).
enum StatSource {
    static func of(_ source: ValueSource?) -> LocalizedStringResource? {
        source.map(resource)
    }

    /// The length's credit: "Apple Music" only when the song's length is recorded as Apple's
    /// (`Song.durationSource`), never because the song has an Apple Music ID; "From your DJ app" when it
    /// came from djay.
    static func resource(_ credit: LengthCredit) -> LocalizedStringResource {
        switch credit {
        case .appleMusic: .statSourceAppleMusic
        case .djApp: .statSourceDjApp
        case .files: .statSourceFiles
        case .backup: .statSourceBackup
        }
    }

    static func resource(_ source: ValueSource) -> LocalizedStringResource {
        switch source {
        case .user: .statSourceYou
        case .djay, .rekordbox, .mixedInKey, .traktor, .serato, .engineDJ: .statSourceDjApp
        case .community: .statSourceCommunity
        case .fullTrackAnalysis: .statSourceWholeFile
        case .fileTags, .musicApp: .statSourceFiles
        case .playlistExport: .statSourcePlaylistExport
        case .web: .statSourceBackup
        case .shared: .statSourceShared
        case .getSongBPM: .statSourceLookup
        case .previewEstimate: .statSourceEstimate
        }
    }
}

private extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let factor = pow(10, Double(places))
        return (self * factor).rounded() / factor
    }
}
