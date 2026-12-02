import StarhopCore
import SwiftUI

/// Sets and chains (docs/design/m1-screens.md, Sets, "The list"): the iPhone's Sets tab, and the main column
/// of the Sets row on iPad and the Mac. A plain list of `SetRow`s over the night, newest change first, with
/// "Sets" and "Chains" headings only when both kinds exist. A tap opens the set, pushed.
///
/// - iPhone: a large title with "2 sets, 1 chain" under it. iPad: the same in the toolbar's inline title.
/// - Mac: an inset list. A click selects, a double click or Return opens, ⌫ and ⌘⌫ ask to delete.
/// - Actions: a trailing swipe and the context menu delete (always asking first, with a dialog holding
///   "Delete Set" or "Delete Chain" and Cancel), and the menu also renames and duplicates. Rename opens the
///   set's page with its title ready to rename; a duplicate is the newest change, so it lands at the top of
///   its group rather than under its original, since the list is ordered by change.
/// - New Set and New Chain, from the plus menu, make "Untitled Set" or "Untitled Chain" and open it ready
///   to rename.
/// - With nothing in the library: "No sets yet" and a gold New Set button.
struct SetsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    /// The sample sky: "Sample sky" under the title, Use My Songs in the bar.
    @Environment(\.isSampleSky) private var isSampleSky
    /// The set a swipe, a menu or ⌫ asked to delete, waiting for its dialog's answer.
    @State private var pendingDelete: PendingDelete?
    #if os(macOS)
    @State private var selection: String?
    @FocusState private var hasKeyboard: Bool
    #endif

    struct PendingDelete: Identifiable, Hashable {
        let id: String
        let name: String
        let kind: Setlist.Kind

        init(_ setlist: Setlist) {
            id = setlist.id
            name = setlist.name
            kind = setlist.kind
        }
    }

    /// One row of the list: a heading, or a set.
    private enum Entry: Identifiable {
        case heading(LocalizedStringResource, id: String)
        case set(Setlist)

        var id: String {
            switch self {
            case let .heading(_, id): "heading." + id
            case let .set(setlist): setlist.id
            }
        }
    }

    var body: some View {
        let setlists = library.setlists
        Group {
            if setlists.isEmpty {
                SetsEmptyState()
            } else {
                list(setlists)
            }
        }
        .background(Color.nightNavy)
        // New Set from another section on iPad and the Mac opens the page in the same turn as it brings this
        // list in, and the detail stack drops the page (its path comes back empty). A rename request that's
        // still waiting means a set was just made to open, so push it again once the list is in place.
        .task(id: app.renameSetRequest?.id) {
            guard !app.isCompact, let request = app.renameSetRequest else { return }
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, app.renameSetRequest == request, app.setsPath.last != .set(request.setID) else { return }
            app.setsPath = [.set(request.setID)]
        }
        .navigationTitle(Text(.sectionSets))
        .navigationSubtitle(isSampleSky ? Text(.sampleSubtitle).foregroundStyle(Color.ink2) : Text(verbatim: subtitle(setlists)))
        #if os(iOS)
        // iPad keeps the title in the bar, inline, whatever the content, as the Library does.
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
            if app.isCompact {
                ToolbarItem(placement: .primaryAction) {
                    newMenu
                }
            } else {
                // New Set, then Add and the inspector, in the order every place keeps.
                ToolbarItem(placement: .primaryAction) {
                    newMenu
                }
                ToolbarSpacer(.fixed, placement: .primaryAction)
                ToolbarItemGroup(placement: .primaryAction) {
                    AddButton()
                    InspectorToolbarButton()
                }
            }
        }
        .confirmationDialog(
            Text(verbatim: pendingDelete?.name ?? ""),
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { isPresented in if !isPresented { pendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { pending in
            Button(role: .destructive) {
                actions.deleteSet(pending.id)
            } label: {
                Text(pending.kind == .chain ? .commandDeleteChain : .commandDeleteSet)
            }
            Button(role: .cancel) {}
        }
    }

    // MARK: - Toolbar

    /// The plus menu, gold as ever. In the sample sky it's `ink1`, as the other glyphs there are, so Use My Songs is
    /// the roots' one gold action (docs/design/sample-sky.md, How it's marked; art director's gate, 2026-12-01).
    @ViewBuilder
    private var newMenu: some View {
        if isSampleSky {
            plusMenu
                .tint(Color.ink1)
        } else {
            plusMenu
        }
    }

    /// New Set and New Chain.
    private var plusMenu: some View {
        Menu {
            Button {
                app.newSet(kind: .set, using: actions)
            } label: {
                SetLabel(.commandNewSet, "list.number")
            }
            Button {
                app.newSet(kind: .chain, using: actions)
            } label: {
                SetLabel(.commandNewChain, "link")
            }
        } label: {
            Label {
                Text(.setsNew)
            } icon: {
                Image(systemName: "plus")
            }
        }
        .accessibilityIdentifier("sets.new")
    }

    /// "2 sets, 1 chain", "3 sets", "1 chain".
    private func subtitle(_ setlists: [Setlist]) -> String {
        let sets = setlists.filter { $0.kind == .set }.count
        let chains = setlists.count - sets
        switch (sets, chains) {
        case (0, 0): return ""
        case (_, 0): return String(localized: .setsCountSets(sets))
        case (0, _): return String(localized: .setsCountChains(chains))
        default: return String(localized: .setsCountBoth(String(localized: .setsCountSets(sets)), String(localized: .setsCountChains(chains))))
        }
    }

    // MARK: - The list

    private func entries(_ setlists: [Setlist]) -> [Entry] {
        let sets = setlists.filter { $0.kind == .set }
        let chains = setlists.filter { $0.kind == .chain }
        // Headings only when both kinds exist; otherwise the list is just rows. Each group is already
        // newest change first (`LibraryModel.setlists`).
        guard !sets.isEmpty, !chains.isEmpty else { return setlists.map(Entry.set) }
        return [.heading(.sectionSets, id: "sets")] + sets.map(Entry.set)
            + [.heading(.setsSectionChains, id: "chains")] + chains.map(Entry.set)
    }

    @ViewBuilder
    private func list(_ setlists: [Setlist]) -> some View {
        let entries = entries(setlists)
        let margin = SetLayout.margin(isCompact: app.isCompact)
        // Read here, not in the menu builders: the Mac builds a selection's menu where the scene's models
        // can't be found, so they're handed down as values.
        let app = app
        let actions = actions
        #if os(macOS)
        List(selection: $selection) {
            rows(entries, margin: margin, app: app, actions: actions)
        }
        .listStyle(.inset)
        .alternatingRowBackgrounds(.disabled)
        .contextMenu(forSelectionType: String.self) { ids in
            if ids.count == 1, let id = ids.first, let setlist = library.setlist(id) {
                SetMenuItems(setlist: setlist, app: app, actions: actions) { pendingDelete = PendingDelete($0) }
            }
        } primaryAction: { ids in
            // A double click, or Return.
            if ids.count == 1, let id = ids.first { app.showSet(id) }
        }
        // With the list focused, ⌫ and ⌘⌫ ask to delete the selected set (it always asks).
        .focused($hasKeyboard)
        .onKeyPress(.delete) { askToDeleteSelection() }
        .onDeleteCommand { _ = askToDeleteSelection() }
        .onAppear { hasKeyboard = true }
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        .animation(Motion.standard, value: entries.map(\.id))
        #else
        List {
            rows(entries, margin: margin, app: app, actions: actions)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        .animation(Motion.standard, value: entries.map(\.id))
        #endif
    }

    @ViewBuilder
    private func rows(_ entries: [Entry], margin: CGFloat, app: AppModel, actions: LibraryActions) -> some View {
        ForEach(entries) { entry in
            switch entry {
            case let .heading(title, _):
                SetsHeading(title: title)
                    .setRowInsets(margin: margin, top: 18, bottom: 4)
                    .listRowSeparator(.hidden)
                    #if os(iOS)
                    .listRowBackground(Color.clear)
                    #endif
                    .selectionDisabled()
            case let .set(setlist):
                row(setlist, isFirst: entry.id == entries.first?.id, margin: margin, app: app, actions: actions)
            }
        }
    }

    #if os(macOS)
    private func row(_ setlist: Setlist, isFirst: Bool, margin: CGFloat, app: AppModel, actions: LibraryActions) -> some View {
        SetRow(setlist: setlist)
            .setRowInsets(margin: margin, top: 8, bottom: 8)
            .listRowSeparatorTint(.hairline)
            .accessibilityIdentifier("sets.row.\(setlist.id)")
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                deleteButton(setlist)
            }
    }
    #else
    private func row(_ setlist: Setlist, isFirst: Bool, margin: CGFloat, app: AppModel, actions: LibraryActions) -> some View {
        Button {
            app.showSet(setlist.id)
        } label: {
            SetRow(setlist: setlist)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                // The row keeps its own colours rather than the button's tint.
                .foregroundStyle(Color.primary)
        }
        .accessibilityIdentifier("sets.row.\(setlist.id)")
        .setRowInsets(margin: margin, top: 8, bottom: 8)
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(.hairline)
        // No line between the title and the first row, as in the Library.
        .listRowSeparator(isFirst ? .hidden : .automatic, edges: .top)
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            deleteButton(setlist)
        }
        .contextMenu {
            SetMenuItems(setlist: setlist, app: app, actions: actions) { pendingDelete = PendingDelete($0) }
        }
    }
    #endif

    private func deleteButton(_ setlist: Setlist) -> some View {
        Button(role: .destructive) {
            pendingDelete = PendingDelete(setlist)
        } label: {
            SetLabel(setlist.kind == .chain ? .commandDeleteChain : .commandDeleteSet, "trash")
        }
        // Red, as iOS's own Delete is: the window's gold tint had turned the swipe gold (2026-11-29), and the
        // Library's Delete Song beside it is red.
        .tint(.red)
    }

    #if os(macOS)
    /// ⌫ and ⌘⌫ on the focused list: asks to delete the selected set.
    private func askToDeleteSelection() -> KeyPress.Result {
        guard let id = selection, let setlist = library.setlist(id) else { return .ignored }
        pendingDelete = PendingDelete(setlist)
        return .handled
    }
    #endif
}

/// What a set's context menu offers in the list: Rename, Duplicate and Delete Set (or Chain), which asks.
struct SetMenuItems: View {
    let setlist: Setlist
    let app: AppModel
    let actions: LibraryActions
    let askToDelete: (Setlist) -> Void

    var body: some View {
        Button {
            // The page opens with its title ready to rename, as a new set's does.
            app.showSet(setlist.id)
            app.requestRenameSet(setlist.id)
        } label: {
            SetLabel(.commandRename, "pencil")
        }
        Button {
            app.duplicateSet(setlist.id, using: actions, opening: false)
        } label: {
            SetLabel(.commandDuplicate, "plus.square.on.square")
        }
        Divider()
        Button(role: .destructive) {
            askToDelete(setlist)
        } label: {
            SetLabel(setlist.kind == .chain ? .commandDeleteChain : .commandDeleteSet, "trash")
        }
    }
}

/// "Sets" or "Chains" over a group of rows, when the list holds both kinds. A row of its own, not a
/// section: a pinned section header would show the rows scrolling under it.
private struct SetsHeading: View {
    let title: LocalizedStringResource

    var body: some View {
        Text(title)
            .font(.headline)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The Sets list with no sets or chains: three hollow stars, "No sets yet", what a set is for, and New Set
/// as a gold word (docs/design/desk/2026-11-28-app-audit.md, F).
struct SetsEmptyState: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryActions.self) private var actions

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(.setsEmptyTitle)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            } icon: {
                // Stars not joined yet: nothing charted here yet.
                UnchartedStars()
            }
        } description: {
            // What a set is for, before there is one (usability-2, 5).
            Text(.setsEmptyMessage)
                .foregroundStyle(Color.ink2)
        } actions: {
            // A word, not a capsule (art-bar rule 16).
            GoldWordButton(.commandNewSet, systemImage: "plus") {
                app.newSet(kind: .set, using: actions)
            }
            .accessibilityIdentifier("sets.new.empty")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nightNavy)
    }
}
