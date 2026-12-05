import StarhopCore
import SwiftUI

/// One set or chain (docs/design/m1-screens.md, Sets, "The set page"), pushed from the Sets list on all three.
///
/// From the top: the flow chart (two songs or more), then one list row per song, each the song's line and the
/// line between it and the next, then "Add Songs…", then "After <last song>" with the songs that could come
/// next. Reorder with `.onMove` (iPhone and iPad in Edit mode, the Mac by dragging), remove with a context
/// menu, a swipe or ⌫ (it never asks, and it undoes), rename from the title menu or the Set menu, and delete
/// with the title menu or the Set menu, which always asks.
///
/// - **A set that isn't there.** The page can open a moment before `LibraryModel.setlists` holds a set made
///   just now, so it waits for it (a blank night). A set that was there and isn't any more (deleted, or New
///   Set undone) pops the page; so does one that never turns up.
/// - **The title.** The set's name in the navigation title with "12 songs, 48 min" under it. Its menu holds
///   Rename, Duplicate and Delete Set. Rename, from there, from the Set menu, and right after New Set,
///   shows a name field at the top of the list: it takes the keyboard with the name selected, Return or
///   leaving it saves (one undo step), Esc on the Mac puts it away unchanged. While it has focus plain keys
///   type (`AppModel.isEditingText`).
/// - **Selection.** On the Mac the list's own selection is `AppModel.selectedSetItemID`, with the arrows,
///   Space (previews the song), and ⌫ (Remove from Set) working from the focused list. On iPad a tap selects
///   in `surface3`. Either way the inspector shows the song. The Set menu's Move Up, Move Down and Remove
///   from Set act on it.
struct SetPage: View {
    let id: String

    var body: some View {
        // Keyed by the set: opening another set while a page is up (New Set, Duplicate) swaps this page for
        // the other's on the same stack slot, and the new one starts from nothing.
        SetPageHost(id: id)
            .id(id)
    }
}

/// The page for one set: finds it, waits for it, and pops when it's gone.
private struct SetPageHost: View {
    let id: String

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    /// Whether the set has been in the library since this page opened, so a set that's gone can pop it.
    @State private var wasPresent = false

    var body: some View {
        let setlist = library.setlist(id)
        Group {
            if let setlist {
                SetPageContent(setlist: setlist)
                    .id(setlist.id)
            } else {
                Color.nightNavy
            }
        }
        .onChange(of: setlist != nil, initial: true) { _, isPresent in
            if isPresent {
                wasPresent = true
            } else if wasPresent {
                pop()
            }
        }
        .task(id: id) {
            // A set that never turns up isn't coming: leave the blank page.
            try? await Task.sleep(for: .seconds(1.5))
            if library.setlist(id) == nil { pop() }
        }
    }

    /// Takes this page off the Sets stack.
    private func pop() {
        if app.renameSetRequest?.setID == id { app.clearRenameSetRequest() }
        if app.deleteSetRequest?.setID == id { app.clearDeleteSetRequest() }
        app.setsPath.removeAll { $0 == .set(id) }
    }
}

#if os(iOS)
/// Booth in the set page's bar on iPhone and iPad: "Booth" beside its headphones (usability-2, 6). Booth is
/// why the set was made, so it has its word, not a bare glyph to guess at. The label is drawn, since the bar
/// draws a `Label` as its glyph alone whatever its style (`.titleAndIcon` left it a 36pt glyph, SidebarTests).
/// It does what `BoothToolbarButton`, the Mac's, does: starts at the set's first song, or resumes the night
/// already playing this set.
private struct SetBoothButton: View {
    let setlist: Setlist

    @Environment(AppModel.self) private var app
    @Environment(BoothModel.self) private var booth

    var body: some View {
        // Its word at every size: the bar caps its type, and with Edit in the title's menu above the default size
        // Booth fits beside the title (art-gaps 20, on iOS 26.5 and 27.2). A long press shows it in the Large
        // Content Viewer.
        Button {
            // A question first when it would put away an open night (`BoothHost` asks).
            if booth.begin(.set(setlist, slotID: nil), from: app) { OpenBooth(app: app)() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "headphones")
                    .accessibilityHidden(true)
                Text(.boothTitle)
            }
            .fixedSize()
        }
        .accessibilityLabel(Text(.boothTitle))
        .accessibilityShowsLargeContentViewer {
            Label {
                Text(.boothTitle)
            } icon: {
                Image(systemName: "headphones")
            }
        }
        .accessibilityIdentifier("set.booth")
    }
}
#endif

// MARK: - Content

private struct SetPageContent: View {
    let setlist: Setlist

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.proGate) private var proGate
    @Environment(\.locale) private var locale
    /// The sample sky: no Share menu, no share card and no exports (a sample is never sent anywhere as someone's own).
    @Environment(\.isSampleSky) private var isSampleSky
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isRenaming = false
    @State private var draftName = ""
    @State private var nameSelection: TextSelection?
    @FocusState private var renameFocused: Bool
    /// The After list for the last song and the songs in the set, worked out again only when those change.
    @State private var afterMemo = AfterMemo()
    /// The set on its way to Apple Music as a playlist (the title menu's Share), until it's saved.
    @State private var appleMusicExport: ExportedSet?
    @State private var preparedShareCard: PreparedShareCard?
    #if os(macOS)
    @FocusState private var listFocused: Bool
    #else
    @State private var editMode: EditMode = .inactive
    #endif
    /// Slots the swipe has just removed, hidden at once in the swipe's own update. The library hears of the
    /// write a moment later, bundled with the chart and After changing, and that late update crashed the
    /// list now and then (UICollectionView's invalid number of items, 2026-11-18). Each slot is dropped from
    /// here once the set's own slots no longer hold it (`pruneRemoving`). Not when the library's `revision`
    /// moves: a set write never moves it, so an undo that put the slot back found it still hidden.
    @State private var removing: Set<String> = []

    private var isChain: Bool { setlist.kind == .chain }

    private var margin: CGFloat { SetLayout.margin(isCompact: app.isCompact) }

    /// The song lines' position column, scaled as theirs is, so Add Songs… and After line up under them.
    @ScaledMetric(relativeTo: .footnote) private var positionWidth: CGFloat = SetLayout.positionWidth

    /// One entry per song that's in the library, in order. A slot whose song has gone isn't shown.
    private var entries: [SetEntry] {
        let shown = setlist.items.compactMap { item in
            removing.contains(item.itemID) ? nil : library.song(item.songID).map { (item, $0) }
        }
        return shown.enumerated().map { index, pair in
            let next = index + 1 < shown.count ? shown[index + 1].1 : nil
            return SetEntry(item: pair.0, song: pair.1, position: index + 1, next: next, saved: next.flatMap { saved(from: pair.1, to: $0) })
        }
    }

    /// The saved transition from `from` into `to`: a plain transition, else a mashup (which joins them from
    /// either side).
    private func saved(from: Song, to: Song) -> StarhopCore.Transition? {
        let edges = library.graph.outEdges(from.id).filter { $0.to == to.id }
        return (edges.first { $0.transition.kind == .transition } ?? edges.first)?.transition
    }

    #if os(iOS)
    /// Above the default text size an iPhone's bar has room for the back button, the title and Booth alone, so
    /// Edit goes into the title's menu, beside Rename, and Booth holds the bar (art-gaps 20). Not the bar's More:
    /// on iOS 26, once its trailing buttons don't all fit, the bar folds every one of them into More, Booth too
    /// (the 17 Pro on iOS 26.5, xLarge to AX5), and iOS 27's visibility priority isn't there to choose. Done,
    /// while editing, is in the bar, where Booth was.
    ///
    /// On iOS 26 it's the title menu at every size (the art director's call, 2026-12-05): at Large a long name
    /// ("Screenshots, Dec 5", the name Read Screenshots gives a set) left no room for both, and iOS 26 folded Booth
    /// and Edit together into More. One steady rule, so Booth keeps the bar whatever the name. iOS 27 pins Booth
    /// itself (`holdsTheBar`), so there Edit stays in the bar where it fits.
    private var editInTitleMenu: Bool {
        guard app.isCompact, !isEditing else { return false }
        if dynamicTypeSize > .large { return true }
        if #available(iOS 27, *) { return false }
        return true
    }
    #endif

    var body: some View {
        let entries = entries
        let songs = entries.map(\.song)
        let share = isSampleSky ? nil : ShareCard(setlist: setlist, songs: songs).map {
            ShareCardRequest(card: $0, libraryRevision: library.revision, locale: locale)
        }
        #if DEBUG
        let pageList = takeList(entries: entries, songs: songs)
        #else
        let pageList = list(entries: entries, songs: songs)
        #endif
        pageList
            .onChange(of: setlist.items.map(\.itemID)) { _, itemIDs in
                pruneRemoving(keeping: itemIDs)
            }
            .overlay {
                if entries.isEmpty {
                    emptyState
                }
            }
            .background(Color.nightNavy)
            .navigationTitle(Text(verbatim: setlist.name))
            .navigationSubtitle(Text(verbatim: SetSummary.text(songs: songs)))
            .toolbarTitleMenu {
                #if os(iOS)
                // Edit, here when the bar has no room for it (`editInTitleMenu`).
                if editInTitleMenu && !entries.isEmpty {
                    Button {
                        withAnimation(Motion.standard.current) { editMode = .active }
                    } label: {
                        SetLabel(.setEdit, "arrow.up.arrow.down")
                    }
                    .accessibilityIdentifier("set.edit.menu")
                }
                #endif
                // A plain button, not `RenameButton`: the system's didn't show in this menu
                // (EditingTests.testRenameFromTheSetPageTitleMenu).
                Button {
                    beginRename()
                } label: {
                    SetLabel(.commandRename, "pencil")
                }
                Button {
                    duplicate()
                } label: {
                    SetLabel(.commandDuplicate, "plus.square.on.square")
                }
                if !isSampleSky {
                    SetShareMenu(setlist: setlist, hasStarMap: share != nil, starMap: preparedShareCard?.matching(share)) {
                        appleMusicExport = $0
                    }
                }
                Button(role: .destructive) {
                    app.requestDeleteSet(setlist.id)
                } label: {
                    SetLabel(isChain ? .commandDeleteChain : .commandDeleteSet, "trash")
                }
            }
            .renameAction { beginRename() }
            .modifier(AppleMusicPlaylistExport(request: $appleMusicExport))
            .prepareShareCard(share, in: library, result: $preparedShareCard)
            #if os(iOS)
            // The title is a menu there, so it stays inline.
            .navigationBarTitleDisplayMode(.inline)
            #endif
            // The bar: Booth, with its word, then Edit; on iPad, Jot and the inspector after them, as every
            // place keeps them. No Add Songs here: the gold "Add Songs…" row under the last song is the
            // page's one Add (usability-2, 6), and the Mac's Set menu still has it.
            .toolbar {
                #if os(iOS)
                // Not while editing on an iPhone: the bar has room for the back button, the title and one button
                // with a word, and with Booth beside it Done went into the bar's "More" overflow, out of sight
                // at the moment it's wanted (GateShotsFinal's testSetPageInEditMode, 2026-11-24). The iPad has
                // room for both.
                // At the largest text sizes an iPhone's bar has room for the title and one button, and iOS moves
                // the rest into More: Booth holds the bar, because it's why the set was made, and Edit, the
                // occasional action, goes into More (art-gaps 20).
                if !(isEditing && app.isCompact) {
                    ToolbarItem(placement: .primaryAction) {
                        SetBoothButton(setlist: setlist)
                    }
                    .holdsTheBar()
                }
                #else
                ToolbarItem(placement: .primaryAction) {
                    // Its word on the Mac too: the page's main action, and a help tag only comes on hover
                    // (usability-2 re-gate).
                    BoothToolbarButton(setlist: setlist)
                        .labelStyle(.titleAndIcon)
                }
                #endif
                #if os(iOS)
                if !entries.isEmpty, !editInTitleMenu {
                    if !(isEditing && app.isCompact) { ToolbarSpacer(.fixed, placement: .primaryAction) }
                    ToolbarItem(placement: .primaryAction) {
                        // Not `EditButton`: in iOS 26 its Done is a gold-filled checkmark with a pale glyph,
                        // about 1.6:1 (the M1 gate). Plain words in the bar's own glass, as the transition
                        // sheet's Done.
                        Button {
                            withAnimation(Motion.standard.current) {
                                editMode = editMode.isEditing ? .inactive : .active
                            }
                        } label: {
                            Text(editMode.isEditing ? .actionDone : .setEdit)
                        }
                        .accessibilityIdentifier("set.edit")
                    }
                    // Done is never in More: it's wanted the moment editing ends (art-gaps 20).
                    .holdsTheBar(isEditing)
                }
                #endif
                if !app.isCompact {
                    ToolbarSpacer(.fixed, placement: .primaryAction)
                    ToolbarItemGroup(placement: .primaryAction) {
                        AddButton()
                        InspectorToolbarButton()
                    }
                }
            }
            #if os(iOS)
            .environment(\.editMode, $editMode)
            .onChange(of: entries.isEmpty) { _, isEmpty in
                if isEmpty { editMode = .inactive }
            }
            #endif
            .confirmationDialog(
                Text(verbatim: setlist.name),
                isPresented: Binding(
                    get: { app.deleteSetRequest?.setID == setlist.id },
                    set: { isPresented in if !isPresented { app.clearDeleteSetRequest() } }
                ),
                titleVisibility: .visible
            ) {
                Button(role: .destructive) {
                    confirmDelete()
                } label: {
                    Text(isChain ? .commandDeleteChain : .commandDeleteSet)
                }
                Button(role: .cancel) {}
            }
            .onChange(of: app.renameSetRequest, initial: true) { _, request in
                guard let request, request.setID == setlist.id else { return }
                app.clearRenameSetRequest()
                beginRename()
            }
            .onChange(of: renameFocused) { _, focused in
                app.isEditingText = focused
                if !focused && isRenaming { finishRename() }
            }
            .onDisappear {
                if isRenaming { finishRename() }
                app.isEditingText = false
            }
    }

    // MARK: - The list

    #if DEBUG
    private static let flowChartID = "take.flowChart"

    /// Gives the capture (video.md) room to scroll the chart up, then follows the list through the set.
    @ViewBuilder
    private func takeList(entries: [SetEntry], songs: [Song]) -> some View {
        if TakeDirector.selected?.name == .setChart {
            ScrollViewReader { proxy in
                list(entries: entries, songs: songs)
                    .takeDirector(.set, ready: SetFlow(songs: songs).isChartable) { action, timing in
                        withAnimation(.easeInOut(duration: 4 * timing.secondsPerBeat)) {
                            switch action {
                            case .command(.flowChart):
                                proxy.scrollTo(Self.flowChartID, anchor: .top)
                            case .command(.setChain):
                                if let last = entries.last { proxy.scrollTo(last.id, anchor: .bottom) }
                            default:
                                break
                            }
                        }
                    }
            }
        } else {
            list(entries: entries, songs: songs)
        }
    }
    #endif

    @ViewBuilder
    private func list(entries: [SetEntry], songs: [Song]) -> some View {
        #if os(macOS)
        @Bindable var app = app
        List(selection: $app.selectedSetItemID) {
            rows(entries: entries, songs: songs)
        }
        .listStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        .animation(Motion.standard, value: entries.map(\.id))
        // The list takes plain keys for its own type-to-select before the menus see them (as the Library's
        // table does), so Space and ⌫ are handled here, as the Song menu's and the Edit menu's would.
        .focused($listFocused)
        .onKeyPress(.space) { playSelection(in: entries) }
        .onKeyPress(.delete) { removeSelection() }
        .onDeleteCommand { _ = removeSelection() }
        .onAppear { listFocused = !isRenaming }
        // Choosing a song shows it in the inspector, as the Library's table does, and gives the list the
        // keyboard (a click leaves it where it was).
        .onChange(of: app.selectedSetItemID) { _, itemID in
            guard let itemID else { return }
            if !renameFocused { listFocused = true }
            if let song = entries.first(where: { $0.id == itemID })?.song { app.showSong(song.id) }
        }
        #else
        List {
            rows(entries: entries, songs: songs)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        .animation(Motion.standard, value: entries.map(\.id))
        #endif
    }

    @ViewBuilder
    private func rows(entries: [SetEntry], songs: [Song]) -> some View {
        if isRenaming {
            renameRow
                .transition(.opacity)
        }
        #if DEBUG
        if TakeDirector.selected?.name == .setChart {
            Color.clear
                .frame(height: 160)
                .setRowInsets(margin: 0, top: 0, bottom: 0)
                .listRowSeparator(.hidden)
                .setClearRowBackground()
                .accessibilityHidden(true)
        }
        #endif
        if SetFlow(songs: songs).isChartable {
            // The free plan's flow chart is its one set's, the first made; on the rest it's locked, and
            // draws in place once Pro comes on.
            SetFlowChart(
                songs: songs,
                onSeePlans: proGate.allowance.showsFlowChart(for: setlist.id, among: library.setlists)
                    ? nil : { proGate.present(.upgrade) }
            )
            #if DEBUG
            .id(Self.flowChartID)
            #endif
            .setRowInsets(margin: margin, top: 4, bottom: 14)
            .listRowSeparator(.hidden)
            .setClearRowBackground()
        }
        ForEach(entries) { entry in
            SetEntryRow(
                entry: entry, setlist: setlist, setlists: library.setlists,
                isFirst: entry.position == 1, isLast: entry.next == nil, isEditing: isEditing
            )
            .setRowInsets(margin: margin)
            .listRowSeparator(.hidden)
            .setClearRowBackground()
        }
        .onMove { offsets, offset in
            move(offsets, to: offset, in: entries)
        }
        // Songs dragged from the Library land where they're let go (SongDrag).
        .dropDestination(for: SongDrag.self) { items, offset in
            insert(items, at: offset, in: entries)
        }
        #if os(iOS)
        // Edit mode's delete, and the swipe: it never asks, and it undoes.
        .onDelete { offsets in
            let itemIDs = offsets.map { entries[$0].id }
            removing.formUnion(itemIDs)
            for itemID in itemIDs where !actions.removeSong(itemID: itemID, fromSet: setlist.id) {
                // The write failed, so the slot is still in the set: show it again.
                removing.remove(itemID)
            }
        }
        #endif
        if !entries.isEmpty {
            addSongsRow
            afterRows(entries: entries)
        }
    }

    /// Forgets the swiped slots the set no longer holds. The write that took one out has landed, so it isn't
    /// shown anyway; if it comes back (undo), it must show.
    private func pruneRemoving(keeping itemIDs: [String]) {
        let live = removing.intersection(itemIDs)
        if live != removing { removing = live }
    }

    /// Whether the list is in Edit mode (iPhone and iPad), where the lines between songs fold away.
    private var isEditing: Bool {
        #if os(iOS)
        editMode.isEditing
        #else
        false
        #endif
    }

    // MARK: - Rows after the songs

    /// `plus` and "Add Songs…" in gold, under the last song: the plus in the position's column, where the
    /// next number would be, and the words in the art's.
    private var addSongsRow: some View {
        Button {
            app.requestPicker(.addToSet(setID: setlist.id))
        } label: {
            HStack(spacing: SetLayout.positionGap) {
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
                    .frame(width: positionWidth, alignment: .leading)
                Text(.commandAddSongs)
                    .font(.body)
            }
            .foregroundStyle(Color.goldText)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("set.add.row")
        .setRowInsets(margin: margin, top: 4, bottom: 0)
        .listRowSeparator(.hidden)
        .setClearRowBackground()
    }

    /// "After Cops & Robbers" and up to six songs that could come next.
    @ViewBuilder
    private func afterRows(entries: [SetEntry]) -> some View {
        if let last = entries.last?.song {
            let candidates = afterMemo.candidates(after: last, in: entries, energyShape: setlist.energyShape, library: library)
            if !candidates.isEmpty {
                Text(.setAfterTitle(last.display.title))
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                    .setRowInsets(margin: margin, top: 22, bottom: 4)
                    .listRowSeparator(.hidden)
                    .setClearRowBackground()
                ForEach(candidates) { candidate in
                    // In the song lines' art column, grouped by space with no dividers (rows.md, 2).
                    SetAfterRow(candidate: candidate, last: last, setlist: setlist)
                        .padding(.leading, positionWidth + SetLayout.positionGap)
                        .setRowInsets(margin: margin, top: 4, bottom: 4)
                        .listRowSeparator(.hidden)
                        .setClearRowBackground()
                }
            }
        }
    }

    /// The After list, worked out once for a last song, the songs in the set and the library's revision.
    @MainActor
    private final class AfterMemo {
        private struct Key: Equatable {
            let lastID: String
            let inSet: Set<String>
            let revision: Int
        }

        private var key: Key?
        private var cached: [SetAfterCandidate] = []

        func candidates(after last: Song, in entries: [SetEntry], energyShape: [Double]?, library: LibraryModel) -> [SetAfterCandidate] {
            let key = Key(lastID: last.id, inSet: Set(entries.map(\.song.id)), revision: library.revision)
            if self.key == key { return cached }
            // The set as it would be with one more song: the slope from the last song into it.
            let slope = MixCheck.setSlope(at: entries.count - 1, count: entries.count + 1, energyShape: energyShape)
            cached = SetAfterSuggestions.candidates(after: last, inSet: key.inSet, slope: slope, library: library)
            self.key = key
            return cached
        }
    }

    // MARK: - Empty

    /// "This set's empty" and a gold Add Songs…. The rename field above it, when there is one, is the list's.
    private var emptyState: some View {
        ContentUnavailableView {
            Label {
                Text(isChain ? .setEmptyChainTitle : .setEmptyTitle)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            } icon: {
                // The Sets symbol, as every other empty list shows its section's (docs/design/about-icon).
                Image(systemName: AppSection.sets.systemImage)
                    .foregroundStyle(.ink3)
            }
        } actions: {
            SetsGoldButton(title: .commandAddSongs, systemImage: "plus") {
                app.requestPicker(.addToSet(setID: setlist.id))
            }
            .accessibilityIdentifier("set.add.empty")
            .padding(.top, 6)
        }
        .padding(.top, isRenaming ? 56 : 0)
    }

    // MARK: - Renaming

    /// The name field, at the top of the list while renaming.
    private var renameRow: some View {
        renameField
            .focused($renameFocused)
            .submitLabel(.done)
            .onSubmit { finishRename() }
            #if os(macOS)
            .onExitCommand { cancelRename() }
            #endif
            .accessibilityIdentifier("set.rename")
            .setRowInsets(margin: margin, top: 4, bottom: 12)
            .listRowSeparator(.hidden)
            .setClearRowBackground()
            .task {
                // Once the row is on screen, the keyboard.
                try? await Task.sleep(for: .milliseconds(80))
                renameFocused = true
            }
            // Then, once the field really has focus, the whole name selected, so typing replaces it. (On a
            // fixed timer the selection could land before the focus did, and typing a new set's name gave
            // "Untitled SetFriday Late": EditingTests.testTypingNamesANewSetOverItsPlaceholder.)
            .onChange(of: renameFocused) { _, focused in
                guard focused, draftName == setlist.name else { return }
                Task { @MainActor in
                    nameSelection = TextSelection(range: draftName.startIndex..<draftName.endIndex)
                }
            }
    }

    /// The field itself: the system's rounded field on the Mac, the plain field on iOS with no box of its own
    /// (rows.md, 2), in the page's bold title size, at least 44pt tall.
    @ViewBuilder
    private var renameField: some View {
        let field = TextField(text: $draftName, selection: $nameSelection) {
            Text(.commandRename)
        }
        .font(.title3.weight(.semibold))
        // The field's label doesn't reach VoiceOver or Voice Control on iOS (the 1.1 walk): said again here.
        .accessibilityLabel(Text(.commandRename))
        #if os(macOS)
        field
            .textFieldStyle(.roundedBorder)
        #else
        field
            .textFieldStyle(.plain)
            .frame(minHeight: 44)
        #endif
    }

    private func beginRename() {
        draftName = setlist.name
        nameSelection = nil
        if isRenaming {
            renameFocused = true
        } else {
            withAnimation(Motion.standard.current) { isRenaming = true }
        }
    }

    /// Saves the name (one undo step; a blank name keeps the old one) and puts the field away.
    private func finishRename() {
        guard isRenaming else { return }
        let name = draftName
        withAnimation(Motion.standard.current) { isRenaming = false }
        renameFocused = false
        app.isEditingText = false
        actions.commit(name, in: .setName(setID: setlist.id))
        #if os(macOS)
        listFocused = true
        #endif
    }

    /// Esc on the Mac: puts the field away and keeps the name as it was.
    private func cancelRename() {
        guard isRenaming else { return }
        withAnimation(Motion.standard.current) { isRenaming = false }
        renameFocused = false
        app.isEditingText = false
        #if os(macOS)
        listFocused = true
        #endif
    }

    // MARK: - Actions

    /// Duplicate: a copy named "Friday Late Copy", opened, so there's something to see.
    private func duplicate() {
        app.duplicateSet(setlist.id, using: actions)
    }

    private func confirmDelete() {
        actions.deleteSet(setlist.id)
        app.clearDeleteSetRequest()
        app.setsPath.removeAll { $0 == .set(setlist.id) }
    }

    /// `.onMove`'s offsets count the songs shown; the store counts every slot, so they're mapped across (the
    /// two differ only when a slot's song has gone from the library).
    private func move(_ offsets: IndexSet, to offset: Int, in entries: [SetEntry]) {
        let slots = setlist.items
        func slotIndex(_ shownIndex: Int) -> Int? {
            slots.firstIndex { $0.itemID == entries[shownIndex].id }
        }
        let sources = IndexSet(offsets.compactMap(slotIndex))
        let destination = offset < entries.count ? (slotIndex(offset) ?? slots.count) : slots.count
        actions.moveSongs(inSet: setlist.id, fromOffsets: sources, toOffset: destination)
    }

    /// A drop's offset counts the songs shown, as `.onMove`'s does.
    private func insert(_ items: [SongDrag], at offset: Int, in entries: [SetEntry]) {
        let songIDs = items.map(\.songID).filter { library.song($0) != nil }
        guard !songIDs.isEmpty else { return }
        let index = offset < entries.count
            ? setlist.items.firstIndex { $0.itemID == entries[offset].id }
            : nil
        actions.addSongs(songIDs, toSet: setlist.id, at: index)
    }

    #if os(macOS)
    /// ⌫ on the focused list: takes the selected song out of the set, without asking (it undoes).
    private func removeSelection() -> KeyPress.Result {
        guard actions.deletableSelection(in: app) != nil else { return .ignored }
        actions.deleteSelection(in: app)
        return .handled
    }

    /// Space on the focused list: plays or pauses the selected song, else the one in the player bar, as
    /// Song > Play Preview does.
    private func playSelection(in entries: [SetEntry]) -> KeyPress.Result {
        if let itemID = app.selectedSetItemID, let song = entries.first(where: { $0.id == itemID })?.song, player.canPlay(song) {
            player.toggle(song)
            return .handled
        }
        guard player.isLoaded else { return .ignored }
        player.toggleCurrent()
        return .handled
    }
    #endif
}

extension View {
    /// A row with no fill of its own, so the page's night shows through. Not on the Mac, where a row's
    /// background would cover the selection.
    @ViewBuilder
    fileprivate func setClearRowBackground() -> some View {
        #if os(iOS)
        listRowBackground(Color.clear)
        #else
        self
        #endif
    }
}

#if os(iOS)
private extension ToolbarContent {
    /// Keeps the item in a crowded bar (iOS 27's visibility priority) while the others go into More first.
    @ToolbarContentBuilder
    func holdsTheBar(_ holds: Bool = true) -> some ToolbarContent {
        if #available(iOS 27, *) {
            visibilityPriority(holds ? .high : .automatic)
        } else {
            self
        }
    }
}
#endif
