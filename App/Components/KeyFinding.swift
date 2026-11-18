import StarhopCore
import SwiftUI

/// Where finding keys stands (docs/design/usability-1.md, 2): of the songs with no key, how many are still
/// to be analysed, and how many have nothing left to try (no preview, or the analysis found no key). Read
/// only, from the library and the analysis queue, so the Star Map's line, the Library's and the badges'
/// spinners all say the same thing; anything else that finds keys (a preview backfill) joins here.
struct KeyFinding: Equatable {
    /// Songs with no key that are waiting for analysis or being analysed.
    let toGo: Int
    /// Songs with no key that nothing is working on.
    let stuck: Int

    /// The one line it shows, if any.
    enum Line: Equatable {
        /// "Finding keys · 218 to go".
        case finding(Int)
        /// "3 songs have no key. Set one on the song's page.": every song left without a key is one nothing
        /// more can be done for.
        case noKey(Int)

        var text: LocalizedStringResource {
            switch self {
            case let .finding(count): .starMapFindingKeys(count)
            case let .noKey(count): .starMapNoKeyCount(count)
            }
        }
    }

    /// Nothing while every song has a key; it goes when the count reaches zero.
    var line: Line? {
        if toGo > 0 { return .finding(toGo) }
        if stuck > 0 { return .noKey(stuck) }
        return nil
    }

    /// Where it stands now. Nil until the analysis queue has looked at the library (a few seconds after
    /// launch), so a song isn't called stuck before anything has had a chance to look at it.
    @MainActor
    static func current(songs: [Song], analysis: PreviewAnalysisQueue?) -> KeyFinding? {
        let debugWaiting = debugWaitingIDs
        guard let analysis, analysis.hasLooked || !debugWaiting.isEmpty else { return nil }
        let pending = analysis.pendingIDs
        var toGo = 0, stuck = 0
        for song in songs where song.effectiveKey == nil {
            if pending.contains(song.id) || debugWaiting.contains(song.id) {
                toGo += 1
            } else {
                stuck += 1
            }
        }
        return KeyFinding(toGo: toGo, stuck: stuck)
    }

    /// Whether the song is waiting for its key to be found: an empty key badge holds a spinner then.
    @MainActor
    static func isWaiting(_ songID: String, analysis: PreviewAnalysisQueue?) -> Bool {
        (analysis?.isPending(songID) ?? false) || debugWaitingIDs.contains(songID)
    }

    /// `-StarhopDemoKeyless pending` (Debug): its songs with no key read as waiting, so the spinners and
    /// "Finding keys" can be shot without the network.
    @MainActor static var debugWaitingIDs: Set<String> = []
}

extension PreviewAnalysisQueue {
    /// Every song waiting or being analysed.
    var pendingIDs: Set<String> {
        inFlight.union(waiting)
    }
}

/// An empty key badge's outline: the badge's shape, 1pt dashed, in `ink3`.
enum EmptyKeyBadge {
    static let dash = StrokeStyle(lineWidth: 1, dash: [3, 2])
}

/// A small `ink3` spinner inside an empty key badge while its song waits to be analysed. Only a badge with
/// no key makes one, so only those rows follow the queue.
struct KeyFindingSpinner: View {
    let songID: String
    /// How wide it's drawn.
    var diameter: CGFloat = 11

    @Environment(PreviewAnalysisQueue.self) private var analysis: PreviewAnalysisQueue?

    #if os(macOS)
    private static let nominal: CGFloat = 16
    #else
    private static let nominal: CGFloat = 20
    #endif

    var body: some View {
        if KeyFinding.isWaiting(songID, analysis: analysis) {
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

/// The one line about finding keys (docs/design/usability-1.md, 2): "Finding keys · 218 to go" while keys are
/// being found, "3 songs have no key. Set one on the song's page." once only those are left, and nothing
/// once every song has a key. `ink2` caption, centred, wrapping rather than cut.
struct KeyFindingLine: View {
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewAnalysisQueue.self) private var analysis: PreviewAnalysisQueue?

    var body: some View {
        if let line = KeyFinding.current(songs: library.songs, analysis: analysis)?.line {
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

/// The sky's "Finding keys" line, just over the arrangement control at the bottom while the sky shows; the
/// Star Map keeps its nameplate and route framing clear of it.
struct SkyKeyFindingOverlay: ViewModifier {
    let isShown: Bool
    let network: NetworkModel
    let isCompact: Bool

    /// The arrangement control's bottom padding and height (`StarMapArrangementControl`), and 8pt more.
    private var clearance: CGFloat { (isCompact ? 12 : 20) + 42 + 8 }

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if isShown {
                    KeyFindingLine()
                        .padding(.horizontal, 16)
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.size.height
                        } action: { height in
                            network.statusLineHeight = height > 0.5 ? height + 8 : 0
                        }
                        .padding(.bottom, clearance)
                        .transition(.opacity)
                        .onDisappear { network.statusLineHeight = 0 }
                }
            }
    }
}
