import StarhopCore
import StarhopStore
import SwiftUI

/// The Star Map's one line about keys (docs/design/usability-1.md, 2): while the library works, the Library
/// subtitle's own words from the same model (`LibraryWork`): "Finding 240 in Apple Music", then "Reading BPM
/// and key, 37 of 240"; once nothing is working and some songs still have no key, "3 songs have no key. Set
/// one on the song's page."; otherwise nothing. Read only, so the sky and the Library always agree, and a
/// song still being matched counts as work, never as one without a key for good.
enum KeyFinding {
    enum Line: Equatable {
        /// Songs being looked up in Apple Music: how many are left.
        case finding(Int)
        /// Previews being read: how many are done, of how many.
        case reading(done: Int, total: Int)
        /// Music files being read: how many are done, of how many.
        case readingFiles(done: Int, total: Int)
        /// Nothing more to try, and this many songs have no key.
        case noKey(Int)
        /// Previews can't load for lack of a connection.
        case offline
        /// Music files wait for Low Power Mode to end (`lowPower`) or the device to cool.
        case filesPaused(lowPower: Bool)
        /// Previews wait for Low Power Mode to end (`lowPower`) or the device to cool.
        case readingPaused(lowPower: Bool)

        var text: LocalizedStringResource {
            switch self {
            case let .finding(remaining): .starMapWorkFinding(remaining)
            case let .reading(done, total): .starMapWorkReading(done, total)
            case let .readingFiles(done, total): .starMapWorkReadingFiles(done, total)
            case let .noKey(count): .starMapNoKeyCount(count)
            case .offline: .starMapWorkOffline
            case .filesPaused(lowPower: true): .starMapWorkFilesPausedLowPower
            case .filesPaused(lowPower: false): .starMapWorkFilesPausedHot
            case .readingPaused(lowPower: true): .starMapWorkReadingPausedLowPower
            case .readingPaused(lowPower: false): .starMapWorkReadingPausedHot
            }
        }
    }

    /// The line now. Nothing about songs without a key until both queues have looked at the library (a few
    /// seconds after launch), so a song isn't called keyless for good before anything has tried.
    @MainActor
    static func line(
        songs: [Song], analysis: PreviewAnalysisQueue?, backfill: CatalogBackfillQueue?, files: FullTrackQueue? = nil
    ) -> Line? {
        guard let analysis, let backfill else { return nil }
        if let work = LibraryWork(backfill: backfill, analysis: analysis, files: files) {
            switch work.stage {
            case let .finding(remaining): return .finding(remaining)
            // The Library's stage, in the sky's words (docs/design/analyzer-states.md, the Star Map's key line).
            case let .readingFiles(done, total): return .readingFiles(done: done, total: total)
            case let .reading(done, total): return .reading(done: done, total: total)
            case let .filesPaused(lowPower): return .filesPaused(lowPower: lowPower)
            case let .readingPaused(lowPower): return .readingPaused(lowPower: lowPower)
            case .waitingForConnection: return .offline
            }
        }
        if !debugWaitingIDs.isEmpty {
            let waiting = songs.count { debugWaitingIDs.contains($0.id) && $0.effectiveKey == nil }
            if waiting > 0 { return .reading(done: 0, total: waiting) }
        }
        guard analysis.hasLooked, backfill.hasLooked else { return nil }
        let keyless = songs.count { $0.effectiveKey == nil }
        // Every Apple Music lookup failed: not songs without a key, a missing connection.
        if keyless > 0, backfill.lastRunAllFailed || analysis.isWaitingForConnection { return .offline }
        return keyless > 0 ? .noKey(keyless) : nil
    }

    /// Whether the song is waiting for its key: being found in Apple Music, or its preview waiting to be
    /// read. An empty key badge holds a spinner then.
    @MainActor
    static func isWaiting(_ songID: String, analysis: PreviewAnalysisQueue?, backfill: CatalogBackfillQueue?) -> Bool {
        (analysis?.isPending(songID) ?? false) || (backfill?.isPending(songID) ?? false) || debugWaitingIDs.contains(songID)
    }

    /// `-StarhopDemoKeyless pending` (Debug): its songs with no key read as waiting, so the spinners and the
    /// line can be shot without the network.
    @MainActor static var debugWaitingIDs: Set<String> = []
}

/// An empty key badge's outline: the badge's shape, a solid 1pt line in `ink3` (art bar rule 11 keeps dashes
/// for buttons and drop targets).
enum EmptyKeyBadge {
    static let outline = StrokeStyle(lineWidth: 1)
}

/// A small `ink3` spinner inside an empty key badge while its song waits for its key. Only a badge with no
/// key makes one, so only those rows follow the queues.
struct KeyFindingSpinner: View {
    let songID: String
    /// How wide it's drawn.
    var diameter: CGFloat = 11

    @Environment(PreviewAnalysisQueue.self) private var analysis: PreviewAnalysisQueue?
    @Environment(CatalogBackfillQueue.self) private var backfill: CatalogBackfillQueue?

    #if os(macOS)
    private static let nominal: CGFloat = 16
    #else
    private static let nominal: CGFloat = 20
    #endif

    var body: some View {
        if KeyFinding.isWaiting(songID, analysis: analysis, backfill: backfill) {
            ProgressView()
                .progressViewStyle(.circular)
                .controlSize(.small)
                .tint(Color.ink3)
                .frame(width: Self.nominal, height: Self.nominal)
                .scaleEffect(diameter / Self.nominal)
                .frame(width: diameter, height: diameter)
                .accessibilityHidden(true)
        }
    }
}

/// The sky's line (`KeyFinding.Line`): `ink2` caption, centred, wrapping rather than cut, gone when there's
/// nothing to say.
struct KeyFindingLine: View {
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewAnalysisQueue.self) private var analysis: PreviewAnalysisQueue?
    @Environment(CatalogBackfillQueue.self) private var backfill: CatalogBackfillQueue?
    @Environment(FullTrackQueue.self) private var fileReading: FullTrackQueue?

    var body: some View {
        if let line = KeyFinding.line(songs: library.songs, analysis: analysis, backfill: backfill, files: fileReading) {
            Text(line.text)
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Color.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                // Over the sky: the labels' night shadow keeps it legible on a bright cloud.
                .shadow(color: .nightNavy, radius: 2)
                .shadow(color: .nightNavy, radius: 2)
                .accessibilityAddTraits(.updatesFrequently)
                .accessibilityIdentifier("starMap.keyFinding")
        }
    }
}

/// The sky's line about keys (MapScreen's `MapOverlays` stacks it just over the iPhone's view control, and
/// at the bottom centre on iPad and the Mac): it tells the Star Map how much room it takes, so the nameplate,
/// a route's framing and the "No key yet" cluster keep clear of it.
struct SkyKeyFindingLine: View {
    let network: NetworkModel
    /// How far its bottom sits above the visible area's (the stack's bottom padding, where nothing is under
    /// it): counted in the room it takes.
    var below: CGFloat = 0

    var body: some View {
        KeyFindingLine()
            .padding(.horizontal, 16)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.height
            } action: { height in
                network.statusLineHeight = height > 0.5 ? height + 8 + below : 0
            }
            .onDisappear { network.statusLineHeight = 0 }
    }
}

/// Tells the sky whether the library is finding keys (`LibraryWork`), so a belt that has to be laid out anew
/// waits until the work stops rather than going on every key found (`NetworkModel.isLibraryWorking`). Its own
/// modifier, so the queues' progress redraws only it.
struct SkyLibraryWork: ViewModifier {
    let network: NetworkModel

    @Environment(PreviewAnalysisQueue.self) private var analysis: PreviewAnalysisQueue?
    @Environment(CatalogBackfillQueue.self) private var backfill: CatalogBackfillQueue?
    @Environment(FullTrackQueue.self) private var fileReading: FullTrackQueue?

    private var isWorking: Bool {
        guard let analysis, let backfill else { return false }
        return LibraryWork(backfill: backfill, analysis: analysis, files: fileReading) != nil
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: isWorking, initial: true) { _, working in
                network.isLibraryWorking = working
            }
    }
}
