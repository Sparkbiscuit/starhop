import SwiftUI

/// What the library is doing in the background, as the Library says it: songs being found in Apple Music
/// (`CatalogBackfillQueue`), then BPM, key and energy being read from their previews
/// (`PreviewAnalysisQueue`). Nil when neither has work, so nothing shows and nothing moves at rest.
struct LibraryWork: Equatable {
    enum Stage: Equatable {
        /// Looking songs up in Apple Music: how many are left.
        case finding(remaining: Int)
        /// Reading previews: how many are done, of how many.
        case reading(done: Int, total: Int)
        /// Apple Music can't be asked, or previews can't load: no connection. Says why the count has stopped.
        case waitingForConnection
    }

    var stage: Stage
    /// How far the stage is, 0 to 1.
    var fraction: Double

    /// The Apple Music lookups come first; the analysis follows them on its own.
    @MainActor
    init?(backfill: CatalogBackfillQueue, analysis: PreviewAnalysisQueue) {
        if backfill.isBusy {
            let total = backfill.runDone + backfill.remaining
            stage = backfill.looksOffline ? .waitingForConnection : .finding(remaining: backfill.remaining)
            fraction = total > 0 ? Double(backfill.runDone) / Double(total) : 0
        } else if analysis.missingRemaining > 0 {
            // Only songs missing a key or BPM count; re-reads of songs that have both run silently, so the
            // line never sits at "0 of 32" over a library that's complete (usability-1 gate, 1).
            let total = analysis.missingDone + analysis.missingRemaining
            stage = analysis.isWaitingForConnection
                ? .waitingForConnection
                : .reading(done: analysis.missingDone, total: total)
            fraction = total > 0 ? Double(analysis.missingDone) / Double(total) : 0
        } else {
            return nil
        }
    }

    /// "finding 240 in Apple Music", "reading BPM and key, 37 of 240": the words after the song count.
    var words: LocalizedStringResource {
        switch stage {
        case let .finding(remaining): .libraryWorkFinding(remaining)
        case let .reading(done, total): .libraryWorkReading(done, total)
        case .waitingForConnection: .libraryWorkOffline
        }
    }
}

/// The Library's small determinate progress (iPad and the Mac, in the toolbar): a thin ring that fills as
/// the background work goes, in `ink2` on a `hairline` track. It never spins; it leaves when the work is done.
struct LibraryWorkRing: View {
    let work: LibraryWork

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 15

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.hairline, lineWidth: 2)
            Circle()
                .trim(from: 0, to: max(0.03, min(1, work.fraction)))
                .stroke(Color.ink2, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.4), value: work.fraction)
        // A toolbar element is 44pt, as the audit expects of everything in a bar, though nothing taps it.
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .accessibilityElement()
        .accessibilityLabel(Text(work.words))
        .accessibilityValue(Text(verbatim: work.fraction.formatted(.percent.precision(.fractionLength(0)))))
        .accessibilityIdentifier("library.work.ring")
    }
}
