import StarhopCore
import StarhopStore
import SwiftUI

/// The Library (docs/design/m0-screens.md, Library): every song, sorted and searchable. A `List` of
/// `SongRow`s on iPhone; a `Table` with BPM, Key, Energy, Links and Added columns on iPad and the Mac.
///
/// The order is `AppModel.sort` (kept in UserDefaults, so it lasts between launches and across size
/// changes), set from the Sort menu or the table's column headers. Search matches title and artist without
/// accents, a key ("8A", "Am") and a tempo within 3 BPM (`LibraryQuery`). ⌘F focuses the search field,
/// and while it has focus Space types a space instead of playing. While a search is on, the subtitle says
/// how many of the songs it shows ("2 of 32 songs"). A search that hides the selected song leaves it
/// selected, with the inspector still on it, as Mail and Music do: it's still the song the Song menu and
/// Space act on, and clearing the search brings its row back selected. The shell shows the empty state
/// itself, so this only ever runs with songs.
///
/// While songs are being found in Apple Music or read for BPM and key in the background, the subtitle says
/// so after the count ("271 songs · finding 240 in Apple Music", then "· reading BPM and key, 37 of 240"),
/// and on iPad and the Mac a small ring in the toolbar fills as it goes (`LibraryWork`). Both leave when the
/// work is done.
///
/// "Fits the selected song" (`AppModel.fitsSongID`, from Show What Fits in a song's menu) narrows the list
/// to the songs the mix check says could come next after it, the tight list (`MixCheckResult.isTightFit`):
/// proven first, then Should work and Needs a trick within 6%, in `MixCheck.shippedRanking`'s order,
/// whatever the sort. A token over the list names the song,
/// and its button shows every song again. The search still narrows within it.
///
/// Files that couldn't be read (docs/design/analyzer-states.md, 16): when a run ends with failures new to
/// him, one notice heads the Library (a row on iPhone, a bar over the table on iPad and the Mac). Opening it
/// shows the Couldn't Read list (`AppModel.showsUnreadFiles`): the Library filtered to those songs in his
/// sort, each with its reason after the artist. No token (desk/2026-11-28-app-audit.md, G): the subtitle says
/// "4 couldn't be read", and a `goldText` "Show All" word in the toolbar, in the search field's row on iPad and
/// the Mac, leaves it. Opening or dismissing the notice marks those failures seen, so it doesn't come back for
/// them.
struct LibraryScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(AppleMusic.self) private var appleMusic
    @Environment(CatalogBackfillQueue.self) private var backfill
    @Environment(PreviewAnalysisQueue.self) private var analysis
    @Environment(FullTrackQueue.self) private var fileReading: FullTrackQueue?
    /// The sample sky: "Sample sky" under the title, Use My Songs in the bar.
    @Environment(\.isSampleSky) private var isSampleSky
    /// While the sample shows, the person's library: an Apple Music song added from the search is theirs.
    @Environment(\.sampleSkyHome) private var sampleSkyHome
    @FocusState private var isSearchFocused: Bool
    @State private var catalog = LibraryCatalogSearch()

    var body: some View {
        @Bindable var app = app
        let query = LibraryQuery(app.searchText)
        let fits = app.fitsSongID.flatMap { library.song($0) }
        let fitted = fits.map(fitting)
        let fitResults = Dictionary((fitted ?? []).map { ($0.song.id, $0.result) }, uniquingKeysWith: { first, _ in first })
        let work = LibraryWork(backfill: backfill, analysis: analysis, files: fileReading)
        let unread = UnreadFiles(songs: library.songs, files: fileReading)
        let showsUnread = app.showsUnreadFiles && fits == nil
        // Sorted once per library change, not on every keystroke in the search field.
        let sorted = library.songs(.order(app.sort.order))
        let songs = query.filter(fitted?.map(\.song) ?? (showsUnread ? sorted.filter { unread.reasons[$0.id] != nil } : sorted))
        let fileReasons = showsUnread ? unread.reasons : [:]
        // Not over a search or a filter: it would read as one of their results.
        let notice: Int? = query.isEmpty && fits == nil && !showsUnread && unread.showsNotice(files: fileReading)
            ? unread.songs.count : nil
        Group {
            if app.isCompact {
                // Ideas is a row at the top; it isn't a song, so it steps aside while a search is on.
                LibraryPhoneList(
                    songs: songs, showsIdeas: query.isEmpty && fits == nil && !showsUnread, fits: fits,
                    fitResults: fitResults, fileReasons: fileReasons, notice: notice, onOpenNotice: { openUnread(unread) },
                    catalog: query.isEmpty ? nil : catalog, onAdd: add
                )
            } else {
                if songs.isEmpty && !query.isEmpty {
                    // Nothing of his matches: Apple Music's songs take the whole page, not a strip under an
                    // empty table.
                    ScrollView {
                        LibraryCatalogPanel(search: catalog, limit: 15, onAdd: add)
                    }
                    .background(Color.nightNavy)
                } else {
                    LibraryTable(songs: songs, fitResults: fitResults, fileReasons: fileReasons)
                        .safeAreaInset(edge: .top, spacing: 0) {
                            // One bar at a time; with none, the Group holds no view and the inset is nothing.
                            Group {
                                if let fits {
                                    LibraryFitsToken(song: fits)
                                } else if let notice {
                                    LibraryFilesNoticeBar(count: notice) {
                                        openUnread(unread)
                                    } dismiss: {
                                        markNoticed(unread)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .background(Color.nightNavy)
                        }
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            if !query.isEmpty {
                                LibraryCatalogPanel(search: catalog, onAdd: add)
                            }
                        }
                        .animation(Motion.standard, value: query.isEmpty)
                }
            }
        }
        // Apple Music, a beat after the search text settles.
        .task(id: app.searchText) {
            await catalog.search(app.searchText, in: appleMusic)
        }
        .overlay {
            if songs.isEmpty && !query.isEmpty && catalog.notInLibrary(library.songs).isEmpty && !catalog.isSearching {
                ContentUnavailableView.search(text: app.searchText.trimmingCharacters(in: .whitespaces))
            } else if songs.isEmpty, query.isEmpty, let fits {
                ContentUnavailableView {
                    Label {
                        Text(.libraryFitsEmpty(fits.display.title))
                            .font(.emptyStateTitle)
                            .foregroundStyle(.primary)
                    } icon: {
                        Image(systemName: "line.3.horizontal.decrease")
                            .foregroundStyle(.ink3)
                    }
                } actions: {
                    Button {
                        app.fitsSongID = nil
                    } label: {
                        Text(.libraryFitsClear)
                    }
                    .foregroundStyle(Color.goldText)
                }
            }
        }
        .background(Color.nightNavy)
        // Delete Song asks here, from a row's swipe or menu, the table's menu, or ⌫ on the table.
        .modifier(DeleteSongDialog())
        .navigationTitle(Text(.sectionLibrary))
        .navigationSubtitle(isSampleSky ? Text(.sampleSubtitle).foregroundStyle(Color.ink2) : subtitle(
            showing: songs.count, searching: !query.isEmpty || fits != nil, unread: showsUnread ? unread.songs.count : nil,
            work: work
        ))
        // The list leaves when its last song has been read or found: there's nothing left in it.
        .onChange(of: unread.songs.isEmpty) { _, isEmpty in
            if isEmpty { app.showsUnreadFiles = false }
        }
        .modifier(LibrarySearch(text: $app.searchText, isCompact: app.isCompact))
        .searchFocused($isSearchFocused)
        .onChange(of: app.searchFocusRequest) {
            isSearchFocused = true
        }
        .onChange(of: isSearchFocused) { _, focused in
            app.isEditingText = focused
        }
        .onDisappear {
            app.isEditingText = false
        }
        #if os(iOS)
        // iPad keeps the title in the bar, inline, whatever the content (an empty search once made it large).
        .navigationBarTitleDisplayMode(app.isCompact ? .large : .inline)
        #endif
        .toolbar {
            // In the sample sky, its one gold word, trailing, before the other glyphs.
            if isSampleSky {
                ToolbarItem(placement: .primaryAction) {
                    SampleUseMineButton()
                }
                .sharedBackgroundVisibility(.hidden)
            }
            // The Couldn't Read list's way out: a word, not a token.
            if showsUnread {
                ToolbarItem(placement: .primaryAction) {
                    LibraryShowAllButton()
                }
                .sharedBackgroundVisibility(.hidden)
            }
            if app.isCompact {
                ToolbarItem(placement: .primaryAction) {
                    LibrarySortMenu()
                }
            } else {
                // The place's own control (Sort), then Add and the inspector, in the order every place
                // keeps (docs/design/navigation.md, the toolbar). Open Backup… lives in Add's menu now.
                // Not at 0%, where a still ring reads as a stuck spinner: the subtitle's words carry that.
                // It fades in at the first song done and out when the work is (usability-1 gate).
                if let work, work.fraction > 0 {
                    ToolbarItem(placement: .primaryAction) {
                        LibraryWorkRing(work: work)
                            .transition(.opacity)
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                ToolbarItem(placement: .primaryAction) {
                    LibrarySortMenu()
                }
                ToolbarSpacer(.fixed, placement: .primaryAction)
                ToolbarItemGroup(placement: .primaryAction) {
                    AddButton()
                    InspectorToolbarButton()
                }
            }
        }
    }

    /// The songs that fit after `song`, with what the mix check says: proven, then Should work and Needs a
    /// trick, leaving out pitch rides past 6% (`MixCheckResult.isTightFit`), in `MixCheck.shippedRanking`'s
    /// order. The bands decide what's in; the baseline only decides the order. A filter narrows, so it's
    /// tighter than Try Next and Booth's Could Work, which keep the rides (2026-11-18: Fits on Language
    /// listed 17 of 32 songs, nearly all of them rides).
    private func fitting(_ song: Song) -> [MixSuggestion] {
        MixCheck.ranked(after: song, among: library.songs, context: library.mixContext)
            .filter(\.result.isTightFit)
    }

    /// The notice opened: those failures are seen, and the Library shows them.
    private func openUnread(_ unread: UnreadFiles) {
        markNoticed(unread)
        app.showUnreadFiles()
    }

    /// The notice won't come back for these failures; a later run's new ones bring it back.
    private func markNoticed(_ unread: UnreadFiles) {
        guard let fileReading, let database = library.database else { return }
        fileReading.markNoticed(unread.songs, in: database)
    }

    /// "32 songs"; while a search is on, how many it shows of them: "2 of 32 songs".
    /// Add: the song goes in with its art, from Apple Music, as a search would have found it.
    private func add(_ candidate: CatalogCandidate) {
        let song = Song(candidate: candidate, origin: SongOrigin(kind: .search, raw: catalog.query))
        // In the sample sky the song is theirs, so it goes into their library, and the sample goes.
        if (sampleSkyHome?.actions ?? actions).addSongs([song]) != nil { Haptics.lightImpact() }
    }

    /// "4 couldn't be read" in the Couldn't Read list (`unread` is how many), "2 of 4 songs" with a search in it.
    private func subtitle(showing shown: Int, searching: Bool, unread: Int?, work: LibraryWork?) -> Text {
        if let unread {
            return searching ? Text(.libraryCountFiltered(shown, total: unread)) : Text(.libraryUnreadSubtitle(unread))
        }
        if searching { return Text(.libraryCountFiltered(shown, total: library.songs.count)) }
        guard let work else { return Text(.libraryCount(library.songs.count)) }
        // Two facts, the count and what's happening: "271 songs · finding 240 in Apple Music".
        let count = String(localized: .libraryCount(library.songs.count))
        return Text(verbatim: count + " · " + String(localized: work.words))
    }
}

/// The Library's search field: always showing under the large title on iPhone, so it's one tap away and
/// never left half drawn while the list settles; in the toolbar on iPad and the Mac.
private struct LibrarySearch: ViewModifier {
    @Binding var text: String
    let isCompact: Bool

    func body(content: Content) -> some View {
        #if os(iOS)
        if isCompact {
            content.searchable(
                text: $text, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(.librarySearchPrompt)
            )
        } else {
            content.searchable(text: $text, prompt: Text(.librarySearchPrompt))
        }
        #else
        content.searchable(text: $text, prompt: Text(.librarySearchPrompt))
        #endif
    }
}

/// The iPhone Library: `LibraryList`'s plain list over the night, with the Ideas row as its first section
/// (docs/design/m1-screens.md, Song page and Library), the way Music puts Playlists at the top of its
/// Library. The song rows are the same `SongRow`s, with the same insets and separators. `showsIdeas` is
/// false while a search is on: the row isn't a search result.
private struct LibraryPhoneList: View {
    let songs: [Song]
    let showsIdeas: Bool
    /// The song the list is filtered to fit after, whose token heads the list.
    let fits: Song?
    /// While it is, what the mix check says about each song after it, for the rows' bands.
    let fitResults: [String: MixCheckResult]
    /// In the Couldn't Read list: each row's reason.
    let fileReasons: [String: LocalizedStringResource]
    /// Files that couldn't be read, new since he last looked: the notice's count.
    let notice: Int?
    let onOpenNotice: () -> Void
    /// While a search is on: Apple Music's songs that aren't in the library, under the library's.
    let catalog: LibraryCatalogSearch?
    let onAdd: (CatalogCandidate) -> Void

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library

    var body: some View {
        ScrollViewReader { proxy in
            list
                // Opened out and folded again (an iPhone Duo): the list starts where the table was, once
                // its rows are in.
                .task(id: app.libraryScrollTarget) {
                    guard let target = app.libraryScrollTarget else { return }
                    try? await Task.sleep(for: .milliseconds(100))
                    guard !Task.isCancelled else { return }
                    app.libraryScrollTarget = nil
                    guard let id = songs.first(where: { target.contains($0.id) })?.id else { return }
                    proxy.scrollTo(id, anchor: .top)
                }
        }
    }

    private var list: some View {
        List {
            if let fits {
                Section {
                    LibraryFitsToken(song: fits)
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                }
            }
            if showsIdeas {
                Section {
                    if let notice {
                        LibraryFilesNoticeRow(count: notice, open: onOpenNotice)
                            .listRowSeparator(.hidden, edges: .top)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                            .listRowSeparatorTint(.hairline)
                    }
                    // Every way songs come in, one tap from the Library (docs/design/usability-1.md, 5).
                    LibraryPlaceRow(section: .importing) { app.showAddSongs() }
                        .listRowSeparator(.hidden, edges: .top)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowSeparatorTint(.hairline)
                    LibraryIdeasRow()
                        // No line between the search field and the first row.
                        .listRowSeparator(.hidden, edges: .top)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowSeparatorTint(.hairline)
                }
            }
            Section {
                ForEach(songs) { song in
                    SongRow(song: song, fit: fitResults[song.id], fileReason: fileReasons[song.id])
                        // On the row itself, under its list modifiers: after them, the visibility wrapper
                        // became the row and the clear row background never reached the cell (black behind
                        // every song).
                        .onScrollVisibilityChange(threshold: 0.5) { shown in
                            app.libraryRow(song.id, isShown: shown, compact: true)
                        }
                        // A row scrolled far off gives its cell to another without saying it went.
                        .onDisappear { app.libraryRow(song.id, isShown: false, compact: true) }
                        // No line between the search field and the first song, when it is the first row.
                        .listRowSeparator(
                            !showsIdeas && fits == nil && song.id == songs.first?.id ? .hidden : .automatic,
                            edges: .top
                        )
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowSeparatorTint(.hairline)
                }
            }
            if let catalog {
                let results = catalog.notInLibrary(library.songs)
                if !results.isEmpty || catalog.isSearching {
                    Section {
                        ForEach(results, id: \.appleMusicId) { candidate in
                            CatalogSongRow(candidate: candidate) { onAdd(candidate) }
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                                .listRowSeparatorTint(.hairline)
                        }
                    } header: {
                        CatalogSectionHeader(isSearching: catalog.isSearching)
                            .nightListHeader()
                    }
                }
            }
            // iCloud sync's quiet status, under the last song, as Photos keeps its own (App/Sync). Not under
            // a search or the Fits filter: it isn't a result.
            if showsIdeas {
                Section {
                    SyncStatusFooter()
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 20, leading: 16, bottom: 16, trailing: 16))
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
    }
}

/// The Library's Ideas row: `lightbulb` in `goldText`, "Ideas", how many there are in `ink2` (left out at
/// none) and the disclosure chevron. It pushes the ideas list (`AppModel.showIdeas()`).
/// A place's row at the top of the iPhone Library, as Ideas' is: its glyph in gold, its name, a chevron.
private struct LibraryPlaceRow: View {
    let section: AppSection
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var glyphSize: CGFloat = 20
    @ScaledMetric(relativeTo: .body) private var glyphColumn: CGFloat = 28

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image.symbol(section.systemImage)
                    .font(.system(size: glyphSize))
                    .foregroundStyle(Color.goldText)
                    .frame(width: glyphColumn)
                    .accessibilityHidden(true)
                // No line limit: at the largest sizes "Add Songs" wraps rather than cuts (audit, 2026-11-18).
                Text(section.title)
                    .font(.body)
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ink3)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("library.place.\(section.rawValue)")
    }
}

private struct LibraryIdeasRow: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @ScaledMetric(relativeTo: .body) private var glyphSize: CGFloat = 20
    @ScaledMetric(relativeTo: .body) private var glyphColumn: CGFloat = 28

    var body: some View {
        let count = library.ideaCount
        Button {
            app.showIdeas()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: AppSection.ideas.systemImage)
                    .font(.system(size: glyphSize))
                    .foregroundStyle(Color.goldText)
                    .frame(width: glyphColumn)
                    .accessibilityHidden(true)
                Text(.sectionIdeas)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if count > 0 {
                    Text(count, format: .number)
                        .font(.body)
                        .monospacedDigit()
                        .foregroundStyle(Color.ink2)
                }
                // The system's disclosure chevron, drawn here since the row is a button, not a link.
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ink3)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // "Ideas, 7 ideas", not "Ideas, 7".
        .accessibilityLabel(Text(.sectionIdeas))
        .accessibilityValue(count > 0 ? Text(.ideasCount(count)) : Text(verbatim: ""))
        .accessibilityIdentifier("ideas.libraryRow")
    }
}

/// The Library's Fits filter, on screen: "Fits Wasted" in a capsule, and a button that shows every song
/// again.
struct LibraryFitsToken: View {
    let song: Song

    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "line.3.horizontal.decrease")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ink2)
                .accessibilityHidden(true)
            // A long title may take a second line rather than be cut: the token says what's hiding songs.
            Text(.libraryFitsToken(song.display.title))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.primary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)
            Button {
                app.fitsSongID = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.body)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.ink2)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -4)
            .accessibilityLabel(Text(.libraryFitsClear))
            .accessibilityIdentifier("library.fits.clear")
        }
        .padding(.leading, 12)
        .frame(minHeight: 36)
        .background(Color.surface2, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.fits")
    }
}
