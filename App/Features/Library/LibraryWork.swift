import StarhopStore
import SwiftUI

/// What the library is doing in the background, as the Library says it: songs being found in Apple Music
/// (`CatalogBackfillQueue`), then imported music files being read from start to end (`FullTrackQueue`),
/// then BPM, key and energy being read from previews (`PreviewAnalysisQueue`). Nil when none has work, so
/// nothing shows and nothing moves at rest.
struct LibraryWork: Equatable {
    enum Stage: Equatable {
        /// Looking songs up in Apple Music: how many are left.
        case finding(remaining: Int)
        /// Reading imported music files: how many files are done, of how many.
        case readingFiles(done: Int, total: Int)
        /// Files are waiting, and none starts until Low Power Mode is off (`lowPower`) or the device cools.
        /// Says why the count has stopped.
        case filesPaused(lowPower: Bool)
        /// Reading previews: how many are done, of how many.
        case reading(done: Int, total: Int)
        /// Previews are waiting, and none starts until Low Power Mode is off (`lowPower`) or the device cools.
        case readingPaused(lowPower: Bool)
        /// Apple Music can't be asked, or previews can't load: no connection. Says why the count has stopped.
        case waitingForConnection
    }

    var stage: Stage
    /// How far the stage is, 0 to 1.
    var fraction: Double

    /// The Apple Music lookups come first, then the files, then the previews. Files count every file
    /// imported and every song still missing its BPM or key; a launch's re-read of a song that has both (the
    /// analyzer improved) runs quietly, as preview re-reads do (docs/plans/analyzer.md, 3.4).
    @MainActor
    init?(backfill: CatalogBackfillQueue, analysis: PreviewAnalysisQueue, files: FullTrackQueue? = nil) {
        if backfill.isBusy {
            let total = backfill.runDone + backfill.remaining
            stage = backfill.looksOffline ? .waitingForConnection : .finding(remaining: backfill.remaining)
            fraction = total > 0 ? Double(backfill.runDone) / Double(total) : 0
        } else if let files, files.visibleRemaining > 0 {
            let total = files.visibleTotal
            switch files.pause {
            case .lowPower?: stage = .filesPaused(lowPower: true)
            case .hot?: stage = .filesPaused(lowPower: false)
            // In the background nothing shows; back in front, the reading goes on.
            case .background?, nil: stage = .readingFiles(done: files.visibleDone, total: total)
            }
            fraction = total > 0 ? Double(files.visibleDone) / Double(total) : 0
        } else if analysis.missingRemaining > 0 {
            // Only songs missing a key or BPM count; re-reads of songs that have both run silently, so the
            // line never sits at "0 of 32" over a library that's complete (usability-1 gate, 1).
            let total = analysis.missingDone + analysis.missingRemaining
            if analysis.isWaitingForConnection {
                stage = .waitingForConnection
            } else if let pause = analysis.pause {
                stage = .readingPaused(lowPower: pause == .lowPower)
            } else {
                stage = .reading(done: analysis.missingDone, total: total)
            }
            fraction = total > 0 ? Double(analysis.missingDone) / Double(total) : 0
        } else {
            return nil
        }
    }

    /// "finding 240 in Apple Music", "reading BPM and key, 37 of 240": the words after the song count.
    var words: LocalizedStringResource {
        switch stage {
        case let .finding(remaining): .libraryWorkFinding(remaining)
        case let .readingFiles(done, total): .libraryWorkReadingFiles(done, total)
        case .filesPaused(lowPower: true): .libraryWorkFilesPausedLowPower
        case .filesPaused(lowPower: false): .libraryWorkFilesPausedHot
        case let .reading(done, total): .libraryWorkReading(done, total)
        case .readingPaused(lowPower: true): .libraryWorkReadingPausedLowPower
        case .readingPaused(lowPower: false): .libraryWorkReadingPausedHot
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
