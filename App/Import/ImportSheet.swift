import StarhopStore
import SwiftUI

/// The import sheet (docs/design/m0-screens.md, Import): reading, then done (with the counts and facts),
/// nothing new, or failed. `.medium` on iPhone, a 440pt form sheet on iPad, 440×340 on the Mac. Errors live
/// here too, never in alerts.
struct ImportSheet: View {
    let state: ImportModel.State
    var onShowMap: () -> Void
    var onDone: () -> Void
    var onChooseAnother: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            switch state {
            case .reading:
                reading
            case let .finished(report) where report.isNothingNew:
                nothingNew(report)
            case let .finished(report):
                done(report)
            case let .failed(failure):
                failed(failure)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .modifier(ImportSheetSizing())
    }

    // MARK: - States

    private var reading: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            ProgressView()
                .controlSize(.large)
            Text(.importReading)
                .font(.headline)
                .foregroundStyle(.ink2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    private func done(_ report: BackupOpeningReport) -> some View {
        VStack(spacing: 20) {
            header(title: Text(.importDoneTitle), fileName: report.fileName)
            HStack(spacing: 10) {
                CountTile(count: report.summary.songs.added, label: Text(.importTileSongs(count: report.summary.songs.added)))
                CountTile(count: report.summary.transitions.added, label: Text(.importTileTransitions(count: report.summary.transitions.added)))
                CountTile(count: report.summary.ideas.added, label: Text(.importTileIdeas(count: report.summary.ideas.added)))
            }
            facts(report)
            Spacer(minLength: 0)
            buttons(primary: Text(.importShowMap), primaryAction: onShowMap)
        }
    }

    private func nothingNew(_ report: BackupOpeningReport) -> some View {
        VStack(spacing: 20) {
            header(title: Text(.importNothingNewTitle), fileName: report.fileName)
            Text(.importNothingNewMessage)
                .font(.body)
                .foregroundStyle(.ink2)
                .multilineTextAlignment(.center)
            Spacer(minLength: 0)
            Button(action: onDone) {
                Text(.actionDone).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.primary)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
    }

    private func failed(_ failure: BackupOpeningFailure) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(.ink2)
                .accessibilityHidden(true)
                .padding(.top, 4)
            Text(failureTitle(failure))
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            if let message = failureMessage(failure) {
                Text(message)
                    .font(.body)
                    .foregroundStyle(.ink2)
                    .multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
            buttons(primary: Text(.importChooseAnother), primaryAction: onChooseAnother)
        }
    }

    // MARK: - Parts

    private func header(title: Text, fileName: String) -> some View {
        VStack(spacing: 6) {
            title
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text(verbatim: fileName)
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func facts(_ report: BackupOpeningReport) -> some View {
        let lines = factLines(report)
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(lines.indices, id: \.self) { index in
                    lines[index]
                }
            }
            .font(.footnote)
            .foregroundStyle(.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func factLines(_ report: BackupOpeningReport) -> [Text] {
        var lines: [Text] = []
        if report.songsWithBPMAndKey > 0 {
            lines.append(Text(.importFactBpmKey(report.songsWithBPMAndKey)))
        }
        if report.songsAlreadyHere > 0 {
            lines.append(Text(.importFactAlreadyHere(report.songsAlreadyHere)))
        }
        if report.summary.skippedTransitions > 0 {
            lines.append(Text(.importFactSkipped(report.summary.skippedTransitions)))
        }
        return lines
    }

    /// Done and the gold action. The sheet is already glass on iOS, so these are solid, not glass on glass.
    private func buttons(primary: Text, primaryAction: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Button(action: onDone) {
                Text(.actionDone)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.primary)
            .keyboardShortcut(.cancelAction)
            Button(action: primaryAction) {
                primary
                    .fontWeight(.semibold)
                    .foregroundStyle(.goldInk)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.starGold)
            .keyboardShortcut(.defaultAction)
        }
        .controlSize(.large)
    }

    private func failureTitle(_ failure: BackupOpeningFailure) -> LocalizedStringResource {
        switch failure {
        case .notBackup: .importErrorNotBackupTitle
        case .newerVersion: .importErrorNewerTitle
        case .unreadable: .importErrorUnreadableTitle
        }
    }

    private func failureMessage(_ failure: BackupOpeningFailure) -> LocalizedStringResource? {
        switch failure {
        case .notBackup: .importErrorNotBackupMessage
        case .newerVersion: .importErrorNewerMessage
        case .unreadable: nil
        }
    }
}

/// A count over its word: "32" over "songs".
private struct CountTile: View {
    let count: Int
    let label: Text

    var body: some View {
        VStack(spacing: 2) {
            Text(count, format: .number)
                .font(.title.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            label
                .font(.footnote)
                .foregroundStyle(.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Color.surface1, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.hairline))
        .accessibilityElement(children: .combine)
    }
}

/// `.medium` on iPhone, a 440pt form sheet on iPad, 440×340 on the Mac.
private struct ImportSheetSizing: ViewModifier {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    func body(content: Content) -> some View {
        #if os(macOS)
        // The Mac's sheet is an opaque window of its own: the night background, as the app's.
        content
            .frame(width: 440, height: 340)
            .background(Color.nightNavy)
        #else
        if sizeClass == .compact {
            content.presentationDetents([.medium])
        } else {
            content
                .frame(width: 440)
                .fixedSize(horizontal: false, vertical: true)
                .presentationSizing(.fitted)
        }
        #endif
    }
}

#if DEBUG
private func sampleReport(skipped: Int = 0, nothingNew: Bool = false) -> BackupOpeningReport {
    var summary = ImportSummary()
    if nothingNew {
        summary.songs.unchanged = 32
    } else {
        summary.songs.added = 32
        summary.transitions.added = 14
        summary.ideas.added = 7
        summary.skippedTransitions = skipped
    }
    return BackupOpeningReport(fileName: "Friday.segue.json", summary: summary, songsWithBPMAndKey: 30, chainStartID: nil)
}

#Preview("Done, dark") {
    ImportSheet(state: .finished(sampleReport()), onShowMap: {}, onDone: {}, onChooseAnother: {})
        .preferredColorScheme(.dark)
}

#Preview("Partial, light") {
    ImportSheet(state: .finished(sampleReport(skipped: 2)), onShowMap: {}, onDone: {}, onChooseAnother: {})
        .preferredColorScheme(.light)
}

#Preview("Nothing new, dark") {
    ImportSheet(state: .finished(sampleReport(nothingNew: true)), onShowMap: {}, onDone: {}, onChooseAnother: {})
        .preferredColorScheme(.dark)
}

#Preview("Failed, light") {
    ImportSheet(state: .failed(.notBackup), onShowMap: {}, onDone: {}, onChooseAnother: {})
        .preferredColorScheme(.light)
}

#Preview("Reading, dark") {
    ImportSheet(state: .reading(fileName: "Friday.segue.json"), onShowMap: {}, onDone: {}, onChooseAnother: {})
        .preferredColorScheme(.dark)
}
#endif
