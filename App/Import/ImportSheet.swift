import StarhopStore
import SwiftUI

/// The import sheet (docs/design/m0-screens.md, Import): reading, then done (with the counts and facts),
/// nothing new, or failed. In every state and on every device the sheet is as tall as what it says, with
/// the buttons 24pt under its last line: a detent on iPhone (the spec's `.medium` left 130pt of nothing
/// above the buttons), a 440pt sheet in the middle of the window on iPad, and 440 wide on the Mac, at most
/// 340 tall. Errors live here too, never in alerts.
///
/// Every word wraps rather than being cut off. At accessibility sizes the three tiles and the two buttons
/// stack, and the sheet scrolls when it's taller than the screen (gate round 3).
///
/// Import from djay (Mac) uses the same sheet with its own words: "Reading djay…", "Imported from djay" with
/// no file name under it, and its own failures, which offer only Done.
struct ImportSheet: View {
    let state: ImportModel.State
    /// Where the import comes from: a backup file, or the djay library.
    var origin: ImportModel.Origin = .backup
    /// The window's size class. Inside a sheet iPadOS reports compact (asking its own made the iPad's sheet
    /// a low detent), so the sheet goes by the window's.
    var isCompact = false
    /// While several music files or a folder are read: how many are done, of how many.
    var readProgress: ImportModel.ReadProgress?
    /// The sets the backup brought (`ImportModel.madeSetIDs`): with any, the done state's gold button is Open Set,
    /// in Show Map's place (1.1.1).
    var madeSetIDs: [String] = []
    var onShowMap: () -> Void
    var onDone: () -> Void
    var onChooseAnother: () -> Void
    /// Open Set: the set's page (the first one's, with several).
    var onOpenSet: () -> Void = {}

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// From the last line of text to the buttons, in every state.
    private static let buttonGap: CGFloat = 24

    private var stacks: Bool { dynamicTypeSize.isAccessibilitySize }

    /// The tiles' fill: on iPad the sheet is the system's own (`ImportSheetSizing`), so they step up to
    /// `surface2`.
    private var tileFill: Color {
        #if os(iOS)
        isCompact ? .surface1 : .surface2
        #else
        .surface1
        #endif
    }

    var body: some View {
        VStack(spacing: 0) {
            switch state {
            case .reading:
                reading
            case let .finished(report) where report.isNothingNew:
                nothingNew(report)
            case let .finished(report):
                done(report, withButtons: !pinsButtons)
            case let .failed(failure):
                failed(failure)
            case let .djayFailed(failure):
                djayFailed(failure)
            case let .fileFailed(failure):
                cannotOpen(title: fileFailureTitle(failure), message: fileFailureMessage(failure))
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 28)
        .padding(.bottom, 20)
        .modifier(ImportSheetSizing(isCompact: isCompact, scrolls: stacks, footer: pinnedButtons))
    }

    /// The iPad's done card at accessibility sizes: it scrolls, and its buttons are pinned under the scroll so both
    /// show whole. With Open Set over Done the card ran past its foot and cut Done (the gate of 2026-12-05).
    private var pinsButtons: Bool {
        #if os(iOS)
        !isCompact && stacks
        #else
        false
        #endif
    }

    /// The done state's buttons, pinned (`pinsButtons`), on the card's own fill.
    private var pinnedButtons: AnyView? {
        guard pinsButtons, case let .finished(report) = state, !report.isNothingNew else { return nil }
        return AnyView(
            doneButtons
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .padding(.bottom, 20)
        )
    }

    // MARK: - States

    private var reading: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0)
            ProgressView()
                .controlSize(.large)
            // Several music files or a folder: how many of how many, as the Library's line says it.
            Group {
                if let readProgress {
                    Text(.importReadingProgress(readProgress.done, readProgress.total))
                } else {
                    Text(readingTitle)
                }
            }
            .font(.headline)
            .monospacedDigit()
            .foregroundStyle(.ink2)
            .accessibilityIdentifier("import.readingTitle")
            // A collection, playlist or music files can be stopped; a backup or djay's library is let finish.
            if origin == .file {
                Button(role: .cancel, action: onDone) {
                    Text(.actionCancel)
                        .foregroundStyle(.ink1)
                }
                // Done's look: the system's glass button, on every device (2026-11-29). Not a filled pill
                // (art-bar.md 16): it's the native iOS 26 and macOS 26 control.
                .buttonStyle(.glass)
                .controlSize(.large)
                    .keyboardShortcut(.cancelAction)
                    .padding(.top, 6)
                    .accessibilityIdentifier("import.cancelReading")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    private var readingTitle: LocalizedStringResource {
        switch origin {
        case .djay: .importHomeDjayReading
        case .file: .importReadingFile
        case .backup: .importReading
        }
    }

    /// The file's name under the headline; djay's library has none to show.
    private func shownName(_ report: BackupOpeningReport) -> String? {
        origin == .djay ? nil : report.fileName
    }

    private func done(_ report: BackupOpeningReport, withButtons: Bool = true) -> some View {
        VStack(spacing: 20) {
            header(title: Text(origin == .djay ? LocalizedStringResource.importHomeDjayDoneTitle : .importDoneTitle), fileName: shownName(report))
            let tiles = stacks ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
            tiles {
                CountTile(count: report.summary.songs.added, label: Text(.importTileSongs(count: report.summary.songs.added)), fill: tileFill, inline: stacks)
                CountTile(count: report.summary.transitions.added, label: Text(.importTileTransitions(count: report.summary.transitions.added)), fill: tileFill, inline: stacks)
                CountTile(count: report.summary.ideas.added, label: Text(.importTileIdeas(count: report.summary.ideas.added)), fill: tileFill, inline: stacks)
            }
            facts(report)
            if withButtons {
                doneButtons
                    .padding(.top, Self.buttonGap - 20)
            }
        }
    }

    /// Done and the gold way on: Show Map, or Open Set when the backup brought sets.
    @ViewBuilder
    private var doneButtons: some View {
        if madeSetIDs.isEmpty {
            buttons(primary: Text(.importShowMap), primaryAction: onShowMap)
        } else {
            // The set is the payoff: its page, not the Star Map.
            buttons(primary: Text(.importOpenSet), primaryAction: onOpenSet, primaryID: "import.openSet")
        }
    }

    private func nothingNew(_ report: BackupOpeningReport) -> some View {
        VStack(spacing: 20) {
            header(title: Text(.importNothingNewTitle), fileName: shownName(report))
            Text(origin == .djay ? LocalizedStringResource.importHomeDjayNothingNewMessage : .importNothingNewMessage)
                .font(.body)
                .foregroundStyle(.ink2)
                .multilineTextAlignment(.center)
            onlyDone
                .padding(.top, Self.buttonGap - 20)
        }
    }

    /// Done as the only way on.
    @ViewBuilder
    private var onlyDone: some View {
        #if os(macOS)
        // Done is the only way on, so it's the Mac's default button, and that's gold here, as Show Map
        // and Choose Another File… are. (Bordered in the label colour, the default button filled white,
        // the only white control in the app: Mac gate.)
        primaryButton(Text(.actionDone), action: onDone)
            .controlSize(.large)
        #else
        Button(action: onDone) {
            Text(.actionDone)
                .foregroundStyle(.ink1)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
        #endif
    }

    /// Import from djay didn't finish: the reason, and Done (there's no file to choose instead).
    private func djayFailed(_ failure: DjayImportFailure) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(.ink2)
                .accessibilityHidden(true)
                .padding(.top, 4)
            Text(djayFailureTitle(failure))
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            if failure == .unrecognized {
                Text(.importErrorNewerMessage)
                    .font(.body)
                    .foregroundStyle(.ink2)
                    .multilineTextAlignment(.center)
            }
            onlyDone
                .padding(.top, Self.buttonGap - 14)
        }
    }

    private func djayFailureTitle(_ failure: DjayImportFailure) -> LocalizedStringResource {
        switch failure {
        case .notFound: .importHomeDjayErrorNotFoundTitle
        case .unrecognized: .importHomeDjayErrorUnrecognizedTitle
        case .unreadable: .importHomeDjayErrorUnreadableTitle
        }
    }

    private func failed(_ failure: BackupOpeningFailure) -> some View {
        cannotOpen(title: failureTitle(failure), message: failureMessage(failure))
    }

    /// A file that didn't open: the reason, and Choose Another File… beside Done.
    private func cannotOpen(title: LocalizedStringResource, message: LocalizedStringResource?) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(.ink2)
                .accessibilityHidden(true)
                .padding(.top, 4)
            Text(title)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(.body)
                    .foregroundStyle(.ink2)
                    .multilineTextAlignment(.center)
            }
            #if os(macOS)
            buttons(primary: Text(.importChooseAnother), primaryAction: onChooseAnother)
                .padding(.top, Self.buttonGap - 14)
            #else
            // At iOS sizes "Choose Another File…" is too long to sit beside Done at half the width, so
            // these stack; the Mac's smaller buttons keep the row.
            VStack(spacing: 10) {
                primaryButton(Text(.importChooseAnother), action: onChooseAnother)
                doneButton
            }
            .controlSize(.large)
            .padding(.top, Self.buttonGap - 14)
            #endif
        }
    }

    // MARK: - Parts

    /// The title over the file's name: on one line, cut in the middle if it must, at standard sizes; whole at
    /// accessibility sizes, a text style down so it reads under the title rather than beside it, and broken
    /// only after a dot or a space ("DJ notes." / "enriched." / "segue.json"), never mid-word (gate round 3).
    /// With no file name (djay), the title alone.
    private func header(title: Text, fileName: String?) -> some View {
        VStack(spacing: 6) {
            title
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            if let fileName {
                Group {
                    if stacks {
                        FileNameLines(name: fileName)
                            .font(.footnote)
                    } else {
                        Text(verbatim: fileName)
                            .font(.subheadline)
                            .multilineTextAlignment(.center)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .foregroundStyle(.ink2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func facts(_ report: BackupOpeningReport) -> some View {
        let lines = factLines(report)
        if !lines.isEmpty {
            // Centred, like the headline and tiles above it (art gap 7).
            VStack(alignment: .center, spacing: 4) {
                ForEach(lines.indices, id: \.self) { index in
                    lines[index]
                }
            }
            .font(.footnote)
            .foregroundStyle(.ink2)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, alignment: .center)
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

    /// Done and the gold action, side by side; at accessibility sizes the gold one over Done. The system's
    /// glass buttons (2026-11-29): Done the plain glass, the action the gold prominent glass with goldInk words.
    /// The native iOS 26 and macOS 26 controls, not the filled pills art-bar.md 16 means.
    @ViewBuilder
    private func buttons(primary: Text, primaryAction: @escaping () -> Void, primaryID: String? = nil) -> some View {
        if stacks {
            VStack(spacing: 10) {
                primaryButton(primary, action: primaryAction)
                    .accessibilityIdentifier(primaryID ?? "")
                doneButton
            }
            .controlSize(.large)
        } else {
            HStack(spacing: 10) {
                doneButton
                primaryButton(primary, action: primaryAction)
                    .accessibilityIdentifier(primaryID ?? "")
            }
            .controlSize(.large)
        }
    }

    private var doneButton: some View {
        Button(action: onDone) {
            Text(.actionDone)
                .foregroundStyle(.ink1)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .keyboardShortcut(.cancelAction)
        .accessibilityIdentifier("import.done")
    }

    private func primaryButton(_ title: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            title
                .fontWeight(.semibold)
                .foregroundStyle(.goldInk)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .tint(.starGold)
        .keyboardShortcut(.defaultAction)
    }

    private func failureTitle(_ failure: BackupOpeningFailure) -> LocalizedStringResource {
        switch failure {
        case .notBackup: .importErrorNotBackupTitle
        case .newerVersion: .importErrorNewerTitle
        case .unreadable: .importErrorUnreadableTitle
        }
    }

    private func fileFailureTitle(_ failure: FileImportFailure) -> LocalizedStringResource {
        switch failure {
        case .notRekordbox: .importErrorNotRekordboxTitle
        case .noTitleColumn: .importErrorNoTitleColumnTitle
        case .noSongs: .importErrorNoSongsTitle
        case .noAudio: .importErrorNoAudioTitle
        case .unsupported: .importErrorUnsupportedTitle
        case .unreadable: .importErrorUnreadableTitle
        }
    }

    private func fileFailureMessage(_ failure: FileImportFailure) -> LocalizedStringResource? {
        switch failure {
        case .notRekordbox: .importErrorNotRekordboxMessage
        case .noTitleColumn: .importErrorNoTitleColumnMessage
        case .unsupported: .importErrorUnsupportedMessage
        case .noSongs, .noAudio, .unreadable: nil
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

/// A file's name over as many lines as it needs, each centred, broken only after a dot or at a space, so no
/// piece of it is cut or hyphenated. The last dot holds ("segue.json" stays together). A piece wider than
/// the line wraps on a line of its own. VoiceOver reads the name whole.
private struct FileNameLines: View {
    let name: String

    var body: some View {
        CentredLines(lineSpacing: 2) {
            ForEach(Array(Self.pieces(of: name).enumerated()), id: \.offset) { _, piece in
                Text(verbatim: piece)
                    .multilineTextAlignment(.center)
                    .layoutValue(key: IsSpace.self, value: piece == " ")
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
    }

    /// "DJ notes.enriched.segue.json": "DJ", " ", "notes.", "enriched.", "segue.json".
    static func pieces(of name: String) -> [String] {
        var pieces: [String] = []
        var current = ""
        for character in name {
            if character == " " {
                if !current.isEmpty { pieces.append(current) }
                pieces.append(" ")
                current = ""
            } else {
                current.append(character)
                if character == "." {
                    pieces.append(current)
                    current = ""
                }
            }
        }
        if !current.isEmpty { pieces.append(current) }
        // Keep the extension with the piece before it.
        if pieces.count >= 2, let last = pieces.last, last != " ", !last.contains("."),
           let before = pieces.dropLast().last, before != " " {
            pieces.removeLast(2)
            pieces.append(before + last)
        }
        return pieces
    }
}

private struct IsSpace: LayoutValueKey {
    static let defaultValue = false
}

/// Lines as wide as it's offered, each centred. A space takes room only between two pieces on one line.
private struct CentredLines: Layout {
    var lineSpacing: CGFloat = 0

    private struct Line {
        var items: [(index: Int, size: CGSize)] = []
        var width: CGFloat = 0
        var height: CGFloat = 0

        mutating func append(_ index: Int, _ size: CGSize) {
            items.append((index, size))
            width += size.width
            height = max(height, size.height)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(within: proposal.width, subviews: subviews)
        let height = lines.reduce(0) { $0 + $1.height } + lineSpacing * CGFloat(max(0, lines.count - 1))
        return CGSize(width: lines.map(\.width).max() ?? 0, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var placed = Set<Int>()
        var y = bounds.minY
        for line in lines(within: bounds.width, subviews: subviews) {
            var x = bounds.minX + (bounds.width - line.width) / 2
            for item in line.items {
                subviews[item.index].place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(item.size))
                placed.insert(item.index)
                x += item.size.width
            }
            y += line.height + lineSpacing
        }
        // A space at the end of a line: nothing to draw.
        for index in subviews.indices where !placed.contains(index) {
            subviews[index].place(at: bounds.origin, anchor: .topLeading, proposal: .zero)
        }
    }

    private func lines(within width: CGFloat?, subviews: Subviews) -> [Line] {
        let limit = width ?? .infinity
        var lines: [Line] = []
        var line = Line()
        var space: (index: Int, size: CGSize)?
        for index in subviews.indices {
            let subview = subviews[index]
            var size = subview.sizeThatFits(.unspecified)
            if subview[IsSpace.self] {
                if !line.items.isEmpty { space = (index, size) }
                continue
            }
            if size.width > limit {
                size = subview.sizeThatFits(ProposedViewSize(width: limit, height: nil))
            }
            let gap = space?.size.width ?? 0
            if !line.items.isEmpty && line.width + gap + size.width > limit {
                lines.append(line)
                line = Line()
            } else if let space {
                line.append(space.index, space.size)
            }
            space = nil
            line.append(index, size)
        }
        if !line.items.isEmpty { lines.append(line) }
        return lines
    }
}

/// A count over its word: "32" over "songs". `inline` (accessibility sizes, the tiles stacked): the count
/// before its word, on one line as long as they fit. The word wraps rather than being cut off.
private struct CountTile: View {
    let count: Int
    let label: Text
    let fill: Color
    let inline: Bool

    var body: some View {
        let layout = inline
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
            : AnyLayout(VStackLayout(spacing: 2))
        layout {
            Text(count, format: .number)
                .font(.title.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
            label
                .font(.footnote)
                .foregroundStyle(.ink2)
                .multilineTextAlignment(inline ? .leading : .center)
        }
        .frame(maxWidth: .infinity, alignment: inline ? .leading : .center)
        .padding(.vertical, 14)
        .padding(.horizontal, inline ? 16 : 6)
        .background(fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.hairline))
        .accessibilityElement(children: .combine)
    }
}

/// How big the sheet is. iPhone: a detent as tall as the content (never under 200pt, the reading
/// spinner's). iPad: 440 wide and as tall as the content, sized by the content itself (`.fitted`), which
/// iPadOS centres in the window, on the system's own sheet (2026-11-29; `surface1` until then, after its glass
/// went olive over a red wash in gate round 3). The Mac: 440 wide and as tall as the content, 340 at most.
///
/// `scrolls` (accessibility sizes): the content scrolls when it's taller than the screen; on iPad the sheet
/// is the system's form size then, wider than 440.
private struct ImportSheetSizing: ViewModifier {
    let isCompact: Bool
    var scrolls = false
    /// Pinned under the scroll on iPad (`ImportSheet.pinsButtons`): the done state's buttons.
    var footer: AnyView? = nil
    @Environment(\.displayScale) private var displayScale
    #if os(iOS)
    @State private var height: CGFloat = 340
    #endif

    static let width: CGFloat = 440
    static let macMaxHeight: CGFloat = 340

    func body(content: Content) -> some View {
        #if os(macOS)
        // The Mac's sheet is an opaque window of its own: the night background, as the app's.
        content
            .frame(width: Self.width)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxHeight: Self.macMaxHeight, alignment: .top)
            .background(Color.nightNavy)
        #else
        if isCompact && scrolls {
            ScrollView {
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = max(200, $0) }
            }
            .scrollBounceBehavior(.basedOnSize)
            .presentationDetents([.height(height)])
        } else if isCompact {
            content
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = max(200, $0) }
                .frame(maxHeight: .infinity, alignment: .top)
                .presentationDetents([.height(height)])
        } else if scrolls {
            ScrollView {
                content
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let footer {
                    // A bar under the scroll, as the other done pages' buttons sit: the card's fill, a hairline on top.
                    footer
                        .background(Color.surface1)
                        .overlay(alignment: .top) {
                            Rectangle().fill(Color.hairline).frame(height: 1 / displayScale)
                        }
                }
            }
            .presentationSizing(.form)
            // Solid, not the system glass: over the map the glass takes an olive cast that the navy tiles fight
            // (gate round 3, item 10). The buttons on it are glass.
            .presentationBackground(Color.surface1)
        } else {
            content
                .frame(width: Self.width)
                .fixedSize(horizontal: false, vertical: true)
                .presentationSizing(.fitted)
                .presentationBackground(Color.surface1)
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

#Preview("djay done, dark") {
    var summary = ImportSummary()
    summary.songs = ImportSummary.Counts(added: 252, updated: 25)
    let report = BackupOpeningReport(fileName: "", summary: summary, songsWithBPMAndKey: 276, chainStartID: nil)
    return ImportSheet(state: .finished(report), origin: .djay, onShowMap: {}, onDone: {}, onChooseAnother: {})
        .preferredColorScheme(.dark)
}

#Preview("djay failed, light") {
    ImportSheet(state: .djayFailed(.unrecognized), origin: .djay, onShowMap: {}, onDone: {}, onChooseAnother: {})
        .preferredColorScheme(.light)
}
#endif
