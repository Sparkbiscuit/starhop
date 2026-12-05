import StarhopCore
import StarhopSources
import StarhopStore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The review of a rekordbox collection, CSV playlist or music files (docs/spec/sources.md), opened from
/// Import a File…, ⌘O, a drop or Open In once the file has read.
///
/// 1. **The review.** The file's name and how many songs. Then, when the file has them, its playlists to
///    make into sets (a CSV's is ticked; a rekordbox collection's wait for a tick), "Save the running order
///    as transitions" for a CSV, and the pairs its history played one into the next, each to keep with a
///    tick ("Select All" over them). Then every song with what it matched: In library, Apple Music, Check
///    this one, or New song (the file's own details), and the BPM and key the file brings. A song's menu
///    changes it: the other matches, Search…, Use the File's Details, Skip. Import saves it all as one undo
///    step.
/// 2. **The summary.** What came in, with Show on Star Map and Done; Open Set in Show on Star Map's place when
///    the import made sets (1.1.1).
///
/// - iPhone and iPad: a navigation stack in the sheet, Import in the bar.
/// - Mac: a 520×640 sheet with its own header and footer, like Paste Notes'.
struct FileImportSheet: View {
    @Bindable var model: FileImportModel
    let onDone: () -> Void

    @Environment(AppleMusic.self) private var music
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The whole-file reading: Import hands it each music file, its scope still held.
    @Environment(FullTrackQueue.self) private var fileReading: FullTrackQueue?
    @State private var pages: [Page] = []

    enum Page: Hashable {
        /// Search for another song for the track with this ID.
        case search(String)
        case summary
    }

    var body: some View {
        Group {
            #if os(iOS)
            phone
            #else
            mac
            #endif
        }
        .background(Color.nightNavy)
        // Matching starts when the review is up and stops when the review is let go (`ImportModel.review`), not
        // when this view disappears: on iPhone the sheet's root appears, disappears and appears again within
        // twenty milliseconds as it's presented, and that disappearance cancelled the matching a moment after
        // it began. A restarted `.task` then found it "already started", and a big folder sat at "Matching 0
        // of 150" for good (Nick pass, 2026-11-25).
        .task { model.start(music: music, library: library) }
        .onChange(of: model.result) { _, result in
            guard result != nil else { return }
            #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
            withAnimation(Motion.standard.current) { pages = [.summary] }
        }
    }

    // MARK: - iPhone and iPad

    #if os(iOS)
    private var phone: some View {
        NavigationStack(path: $pages) {
            FileImportReview(model: model, onSearch: { pages.append(.search($0)) })
                .navigationTitle(reviewTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .cancel) { onDone() }
                    }
                    ToolbarItem(placement: .primaryAction) { importButton }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if model.importFailed {
                        NotesBottomBar { importFailedNote }
                    }
                }
                .navigationDestination(for: Page.self) { page in
                    switch page {
                    case let .search(trackID):
                        NoteSearchPage(reference: model.track(trackID)?.reference) { choice in
                            model.choose(choice, for: trackID)
                            pages.removeAll { $0 == .search(trackID) }
                        }
                    case .summary:
                        summaryPage
                            .navigationBarBackButtonHidden(true)
                            .safeAreaInset(edge: .bottom, spacing: 0) {
                                NotesBottomBar { summaryButtons }
                            }
                    }
                }
        }
    }
    #endif

    // MARK: - Mac

    #if os(macOS)
    private var mac: some View {
        VStack(spacing: 0) {
            Group {
                switch pages.last {
                case nil: reviewTitle
                case .search?: Text(.pasteNotesSearchTitle)
                case .summary?: Text(verbatim: model.fileName)
                }
            }
            .font(.headline)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)
            .accessibilityAddTraits(.isHeader)
            Divider()
            Group {
                switch pages.last {
                case nil:
                    FileImportReview(model: model, onSearch: { trackID in
                        withAnimation(Motion.standard.current) { pages.append(.search(trackID)) }
                    })
                case let .search(trackID)?:
                    NoteSearchPage(reference: model.track(trackID)?.reference) { choice in
                        model.choose(choice, for: trackID)
                        pop()
                    }
                case .summary?:
                    summaryPage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            HStack(spacing: 8) {
                switch pages.last {
                case nil:
                    Button(role: .cancel) { onDone() }
                        .keyboardShortcut(.cancelAction)
                        .buttonStyle(.glass)
                    if model.importFailed { importFailedNote }
                    Spacer(minLength: 0)
                    NotesGoldButton(title: .pasteNotesImport) { model.performImport(actions: actions, fileReading: fileReading, database: library.database) }
                        .disabled(!model.canImport)
                        .keyboardShortcut(.return, modifiers: .command)
                        .accessibilityIdentifier("fileImport.import")
                case .search?:
                    Button { pop() } label: { Text(.commandBack) }
                        .keyboardShortcut(.cancelAction)
                        .buttonStyle(.glass)
                    Spacer(minLength: 0)
                case .summary?:
                    Spacer(minLength: 0)
                    summaryButtons
                }
            }
            .controlSize(.large)
            .padding(12)
        }
        .frame(width: 520, height: 640)
    }

    private func pop() {
        withAnimation(Motion.standard.current) {
            if !pages.isEmpty { pages.removeLast() }
        }
    }
    #endif

    // MARK: - The review

    private var reviewTitle: Text {
        model.matchesCatalog && model.isMatching
            ? Text(.pasteNotesMatching(model.matchedCount, model.total))
            : Text(.pasteNotesReviewTitle)
    }

    private var importButton: some View {
        Button {
            model.performImport(actions: actions, fileReading: fileReading, database: library.database)
        } label: {
            Text(.pasteNotesImport)
                .fontWeight(.semibold)
        }
        .disabled(!model.canImport)
        .keyboardShortcut(.return, modifiers: .command)
        .accessibilityIdentifier("fileImport.import")
    }

    private var importFailedNote: some View {
        Text(.fileImportFailed)
            .font(.footnote)
            .foregroundStyle(.ink2)
    }

    // MARK: - The summary

    private var summaryLines: [LocalizedStringResource] {
        guard let result = model.result else { return [] }
        var lines: [LocalizedStringResource] = []
        if result.newSongs > 0 { lines.append(.pasteNotesDoneSongs(result.newSongs)) }
        if result.transitions > 0 { lines.append(.pasteNotesDoneTransitions(result.transitions)) }
        if result.setNames.count == 1, let name = result.setNames.first {
            lines.append(.appleMusicImportDoneSet(name))
        } else if result.setNames.count > 1 {
            lines.append(.appleMusicImportDoneSets(result.setNames.count))
        }
        if result.songsAlreadyHere > 0 { lines.append(.importFactAlreadyHere(result.songsAlreadyHere)) }
        return lines
    }

    /// What came in, centred: the tick, the headline, a line for each of the rest. Plain text styles that
    /// wrap and scroll at every size (ContentUnavailableView capped the type and cut "Made a set: …" short).
    private var summaryPage: some View {
        let lines = summaryLines
        let hasNews = model.result?.isNothingNew == false
        return GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.circle")
                        .font(.largeTitle)
                        .foregroundStyle(.goldText)
                        .accessibilityHidden(true)
                    Text(hasNews ? lines.first ?? .pasteNotesDoneNothing : .pasteNotesDoneNothing)
                        .font(.emptyStateTitle)
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(lines.dropFirst(hasNews ? 1 : 0).enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.body)
                            .foregroundStyle(.ink2)
                    }
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(24)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        // A pushed page draws the system grey unless told; the bar under it is the night.
        .background(Color.nightNavy)
    }

    /// Done, and the gold way on: Open Set when the import made sets (1.1.1), else Show in Star Map. As Paste Notes'
    /// summary: beside the gold one Done is the plain glass in `ink1`, under it at accessibility sizes.
    @ViewBuilder
    private var summaryButtons: some View {
        let setIDs = model.result?.setIDs ?? []
        let songID = model.result?.showSongID
        if !setIDs.isEmpty || songID != nil {
            DoneAndGoldLayout(stacks: dynamicTypeSize.isAccessibilitySize) {
                summaryDone(beside: true)
                if !setIDs.isEmpty {
                    // The set is the payoff: its page, not the Star Map (the first one's, with several).
                    NotesGoldButton(title: .importOpenSet) {
                        app.openMadeSets(setIDs)
                        onDone()
                    }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("fileImport.openSet")
                } else if let songID {
                    NotesGoldButton(title: .commandShowOnMap) {
                        app.showOnMap(songID)
                        onDone()
                    }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("fileImport.showMap")
                }
            }
        } else {
            summaryDone(beside: false)
        }
    }

    private func summaryDone(beside: Bool) -> some View {
        Button { onDone() } label: {
            Group {
                if beside {
                    Text(.actionDone).foregroundStyle(Color.ink1)
                } else {
                    Text(.actionDone)
                }
            }
                .font(.body.weight(.semibold))
                #if os(iOS)
                // Its own width beside the gold one, so that keeps to one line; the row's width alone or stacked.
                .frame(maxWidth: beside && !dynamicTypeSize.isAccessibilitySize ? nil : .infinity)
                .padding(.horizontal, beside ? 10 : 0)
                #endif
        }
        .buttonStyle(.glass)
        .keyboardShortcut(beside ? .cancelAction : .defaultAction)
        .controlSize(.large)
        .accessibilityIdentifier("fileImport.done")
    }
}

// MARK: - The list

/// The review's list: the file, its sets, its history's pairs, then its songs.
private struct FileImportReview: View {
    @Bindable var model: FileImportModel
    let onSearch: (String) -> Void

    var body: some View {
        List {
            Section {
                header
                    .reviewRow()
            }
            if !model.batch.playlists.isEmpty {
                Section {
                    ForEach(model.batch.playlists) { playlist in
                        TickRow(
                            isOn: model.pickedPlaylists.contains(playlist.id),
                            title: Text(verbatim: playlist.name),
                            caption: Text(.libraryCount(playlist.trackIDs.count))
                        ) {
                            Haptics.selection()
                            model.togglePlaylist(playlist.id)
                        }
                        .accessibilityIdentifier("fileImport.playlist.\(playlist.id)")
                        .reviewRow()
                    }
                    if case .csv = model.batch.source {
                        Toggle(isOn: $model.savesRunningOrder) {
                            Text(.fileImportRunningOrder)
                                .font(.body)
                        }
                        .toggleStyle(.switch)
                        .tint(.starGold)
                        .accessibilityIdentifier("fileImport.runningOrder")
                        .reviewRow()
                    }
                } header: {
                    sectionHeader(.fileImportSectionSets)
                }
            }
            if !model.batch.suggestions.isEmpty {
                Section {
                    ForEach(model.batch.suggestions) { suggestion in
                        TickRow(
                            isOn: model.pickedSuggestions.contains(suggestion.id),
                            title: Text(verbatim: "\(model.title(of: suggestion.fromTrackID)) → \(model.title(of: suggestion.toTrackID))"),
                            caption: Text(.fileImportSuggestionSessions(suggestion.sessionCount))
                        ) {
                            Haptics.selection()
                            model.toggleSuggestion(suggestion.id)
                        }
                        .reviewRow()
                    }
                } header: {
                    // The header's inset goes on the whole row, as the others' do: on the title alone it
                    // added to the list's own and stood 16pt in from Make Sets and Songs.
                    HStack {
                        sectionTitle(.fileImportSectionHistory)
                        Spacer(minLength: 8)
                        Button {
                            model.pickAllSuggestions(!model.areAllSuggestionsPicked)
                        } label: {
                            Text(model.areAllSuggestionsPicked ? .appleMusicImportSelectNone : .appleMusicImportSelectAll)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.goldText)
                                // A 44pt target, though the words are a header's size.
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .textCase(nil)
                        .accessibilityIdentifier("fileImport.selectAllSuggestions")
                    }
                    #if os(iOS)
                    // The 44pt target already gives the row its height: the header's own padding comes back.
                    .padding(.vertical, -8)
                    #endif
                    .nightListHeader()
                }
            }
            Section {
                ForEach(model.batch.tracks) { track in
                    TrackReviewRow(
                        track: track,
                        row: model.rows[track.id],
                        isPending: model.matchesCatalog && !model.isMatched(track.id),
                        onChoose: { model.choose($0, for: track.id) },
                        onSearch: { onSearch(track.id) }
                    )
                    .reviewRow()
                }
            } header: {
                sectionHeader(.pasteNotesSectionSongs)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: model.fileName)
                .font(.headline)
                .foregroundStyle(.primary)
                .lineLimit(2)
                .truncationMode(.middle)
            Text(.libraryCount(model.batch.tracks.count))
                .font(.subheadline)
                .monospacedDigit()
                .foregroundStyle(.ink2)
            if model.batch.source == .rekordbox {
                Text(.fileImportRekordboxNotAffiliated)
                    .font(.footnote)
                    .foregroundStyle(.ink2)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func sectionHeader(_ title: LocalizedStringResource) -> some View {
        sectionTitle(title)
            .nightListHeader()
    }

    private func sectionTitle(_ title: LocalizedStringResource) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.ink2)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
    }
}

private extension View {
    /// A review row on the night, with the app's hairline between rows.
    func reviewRow() -> some View {
        listRowBackground(Color.clear)
            #if os(iOS)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            #endif
            .listRowSeparatorTint(.hairline)
    }
}

/// A row with a tick at the end: a playlist to make a set from, or a pair to keep as a transition. The whole
/// row is the button.
private struct TickRow: View {
    let isOn: Bool
    let title: Text
    let caption: Text
    let onTap: () -> Void

    @ScaledMetric(relativeTo: .body) private var tickSize: CGFloat = 24
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// At accessibility sizes the words wrap as far as they need, rather than end in "…".
    private var wraps: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    title
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(wraps ? nil : 2)
                    caption
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.ink2)
                        .lineLimit(wraps ? nil : 1)
                }
                .fixedSize(horizontal: false, vertical: wraps)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: tickSize * 0.92))
                    .foregroundStyle(isOn ? Color.goldText : Color.ink3)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: tickSize, height: tickSize)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// One track: what the file calls it, and under it what it matched, which a tap changes through a menu. The
/// match is the cover, the title, the artists, one word about it (In library, Apple Music, Check this one,
/// New song, Skipped) with a small glyph, and the BPM and key the file brings.
private struct TrackReviewRow: View {
    let track: ImportedTrack
    let row: NoteRow?
    let isPending: Bool
    let onChoose: (NoteChoice) -> Void
    let onSearch: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var wraps: Bool { dynamicTypeSize.isAccessibilitySize }

    /// The choice in effect: a track with no row comes in as the file has it.
    private var choice: NoteChoice {
        row?.choice ?? .typed
    }

    var body: some View {
        if isPending {
            pending
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Menu {
                    menu
                } label: {
                    match
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityHint(Text(.pasteNotesMenuChoose))
                .accessibilityIdentifier("fileImport.track.\(track.id)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// "Title - Artist" as the file has it, when the match's title isn't the file's.
    private var fileTitleWhenDifferent: String? {
        guard choice.isFound, TextNormalizer.normalize(title) != TextNormalizer.normalize(track.title) else { return nil }
        return track.reference.raw
    }

    private var title: String {
        switch choice {
        case let .library(song): song.title
        case let .catalog(candidate): candidate.title
        case .typed, .idea, .skip: track.title
        }
    }

    private var artists: String {
        switch choice {
        case let .library(song): song.artist
        case let .catalog(candidate): candidate.artist
        case .typed, .idea, .skip: track.artist
        }
    }

    /// The match's cover and words, side by side with the facts trailing; at accessibility sizes stacked,
    /// the cover (and the facts) on a line of their own above words that take the full width, so no name
    /// breaks inside a word (the audit, 2026-11-28: "Ru / m / bl / e").
    private var match: some View {
        Group {
            if wraps {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .center, spacing: 12) {
                        NoteCover(choice: choice, size: 44)
                        Spacer(minLength: 0)
                        facts
                    }
                    words
                }
            } else {
                HStack(spacing: 12) {
                    NoteCover(choice: choice, size: 44)
                    words
                    facts
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.body)
                .foregroundStyle(choice == .skip ? Color.ink2 : Color.primary)
                .lineLimit(wraps ? nil : 1)
            Text(verbatim: artists.isEmpty ? " " : artists)
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(wraps ? nil : 1)
            status
            // What the file calls it, when the match is called something else ("Studio Edit" matched
            // to "Radio Edit"): inside the row, quietly (desk 2026-11-17-imports, should-fix 4).
            if let fileName = fileTitleWhenDifferent {
                Text(.fileImportFrom(fileName))
                    .font(.caption)
                    .foregroundStyle(.ink2)
                    .lineLimit(wraps ? nil : 1)
            }
        }
        .fixedSize(horizontal: false, vertical: wraps)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The key and BPM the file brings, where every song row has them; the whole row is the match menu's
    /// label, so it needs no chevrons (should-fix 3). With neither (a music file before it's read), nothing:
    /// an empty key outline alone in the row read as a checkbox (Nick pass, 504 dry run). The key comes once
    /// Starhop reads the file.
    @ViewBuilder
    private var facts: some View {
        if choice != .skip, track.key?.value != nil || track.bpm?.value != nil {
            SongRowFacts(key: track.key?.value, bpm: track.bpm?.value)
        }
    }

    /// "124 BPM, 8A", as the file has them, for VoiceOver.
    private var values: String? {
        var parts: [String] = []
        if let bpm = track.bpm?.value { parts.append(BPMText.accessibilityLabel(bpm)) }
        if let key = track.key?.value { parts.append(Camelot.formatKey(key)) }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    private var statusParts: (String, LocalizedStringResource, Color) {
        if let row, row.searchFailed, !row.choice.isFound, row.choice != .skip {
            return ("wifi.exclamationmark", .pasteNotesRowSearchFailed, .ink2)
        }
        return switch choice {
        case .library: ("checkmark", .appleMusicImportInLibrary, .ink2)
        case .catalog where row?.confidence == .exact: ("plus", .jotAppleMusic, .ink2)
        case .catalog: ("exclamationmark.triangle", .pasteNotesRowCheck, .bandTrick)
        case .typed, .idea: ("plus", .jotNewSongBadge, .ink2)
        case .skip: ("xmark", .pasteNotesRowSkipped, .ink2)
        }
    }

    private var status: some View {
        let (symbol, words, tint) = statusParts
        return HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.caption2.weight(.semibold))
            Text(words)
        }
        .font(.caption)
        .foregroundStyle(tint)
        .lineLimit(1)
    }

    private var spoken: String {
        let (_, words, _) = statusParts
        return [title, artists, String(localized: words), values ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// A track still being matched: its cover, its title and "Matching…", with a spinner trailing; at
    /// accessibility sizes the cover and spinner on a line above the words, as the match is.
    private var pending: some View {
        Group {
            if wraps {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        NoteCover(choice: nil, size: 44)
                        Spacer(minLength: 0)
                        ProgressView()
                            .controlSize(.small)
                    }
                    pendingWords
                }
            } else {
                HStack(spacing: 12) {
                    NoteCover(choice: nil, size: 44)
                    pendingWords
                    Spacer(minLength: 0)
                    ProgressView()
                        .controlSize(.small)
                }
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private var pendingWords: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: track.title)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(wraps ? nil : 1)
            Text(.pasteNotesRowMatching)
                .font(.caption)
                .foregroundStyle(.ink2)
        }
        .fixedSize(horizontal: false, vertical: wraps)
    }

    @ViewBuilder
    private var menu: some View {
        let alternatives = row?.alternatives ?? []
        ForEach(Array(alternatives.enumerated()), id: \.offset) { _, alternative in
            Button {
                onChoose(alternative)
            } label: {
                if choice.isSame(as: alternative) {
                    Label { Text(verbatim: Self.name(of: alternative)) } icon: { Image(systemName: "checkmark") }
                } else {
                    Text(verbatim: Self.name(of: alternative))
                }
            }
        }
        if !alternatives.isEmpty { Divider() }
        Button(action: onSearch) {
            Label { Text(.pasteNotesMenuSearch) } icon: { Image(systemName: "magnifyingglass") }
        }
        Divider()
        Button {
            onChoose(.typed)
        } label: {
            Label { Text(.fileImportMenuOwn) } icon: { Image(systemName: choice == .typed ? "checkmark" : "doc") }
        }
        Button {
            onChoose(.skip)
        } label: {
            Label { Text(.pasteNotesMenuSkip) } icon: { Image(systemName: choice == .skip ? "checkmark" : "xmark") }
        }
    }

    private static func name(of choice: NoteChoice) -> String {
        switch choice {
        case let .library(song): [song.title, song.artist].filter { !$0.isEmpty }.joined(separator: ", ")
        case let .catalog(candidate): [candidate.title, candidate.artist].filter { !$0.isEmpty }.joined(separator: ", ")
        case .typed, .idea, .skip: ""
        }
    }
}

// MARK: - Presenting

extension View {
    /// Presents a file's review as a sheet: a form sheet on iPhone and iPad, a 520×640 sheet on the Mac.
    /// The window's `AppModel` and `LibraryActions` go with it, since this sits outside where the window
    /// puts them in the environment.
    func fileImportSheet(
        _ model: Binding<FileImportModel?>, app: AppModel, actions: LibraryActions, onDismiss: @escaping () -> Void = {}
    ) -> some View {
        sheet(item: model, onDismiss: onDismiss) { review in
            FileImportSheet(model: review) { model.wrappedValue = nil }
                .environment(app)
                .environment(actions)
                .preferredColorScheme(.dark)
                #if os(iOS)
                // Outside RootView's tint: the ✕ and Import go gold like Jot's (desk 2026-11-17-imports, 1).
                .tint(.goldText)
                .presentationDetents([.large])
                .presentationSizing(.form)
                #endif
        }
    }
}
