import StarhopCore
import SwiftUI

/// Ideas (docs/design/m1-screens.md, Ideas): the lines from notes that aren't songs yet, newest first. The
/// sidebar's Ideas row on iPad and the Mac; pushed from the Library's Ideas row on iPhone. Titled "Ideas"
/// with "7 ideas" under it, and a `plus` for New Idea in the toolbar.
///
/// - **A row** says what the idea is: a glyph by kind (an artist `person`, a note `text.quote`, an
///   unresolved line `magnifyingglass`, a song still to find) and its words, up to three lines (they're the user's own).
/// - **A tap** opens Go to Song with the idea's words as the query (`IdeaLookup`). On the Mac a click only
///   selects, so ⌫ can delete it; a double click or Return opens it.
/// - **Delete** never asks and is undoable (`LibraryActions.deleteIdea`): a trailing swipe, the context menu,
///   and on the Mac ⌫ from the focused list, which takes plain keys for type-to-select before the menu
///   sees them (`onKeyPress`, as the Library table does for Space). The list's selection is
///   `AppModel.selectedIdeaID`, which the Edit menu's Delete acts on.
/// - **New Idea** puts a draft row at the top with a focused field (`AppModel.isEditingText` while it has
///   focus, so Space types a space). Return keeps it (`LibraryActions.newIdea(text:)`), as does leaving the
///   field; an empty one goes away, and Esc drops it. The saved row takes the draft's place in one frame.
/// - **Empty:** three hollow stars (`UnchartedStars`), "No ideas yet" and a line on what goes here.
/// - **The look:** the list sits on the night on iPhone and iPad alike, with no card round it (the app audit,
///   2026-11-28, finding 14).
struct IdeasScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    /// The sample sky: on iPad and the Mac, where Ideas is a root, "Sample sky" under the title and Use My Songs.
    @Environment(\.isSampleSky) private var isSampleSky

    /// New Idea's row, until it's saved or dropped.
    @State private var draft: Draft?
    /// The idea whose Go to Song is up.
    @State private var lookupID: String?
    @FocusState private var isDraftFocused: Bool
    #if os(macOS)
    /// The list has the keyboard, so ⌫ reaches it and Up and Down move the selection.
    @FocusState private var listHasKeyboard: Bool
    #endif

    private static let draftRowID = "ideas.draft"

    /// What New Idea's row holds. Once Return has saved it, it waits (showing its words as a plain row) for
    /// the saved idea to arrive from the library and take its place, so the list never blinks.
    private struct Draft: Equatable {
        let id = UUID()
        var text = ""
        var committedID: String?

        var isCommitted: Bool { committedID != nil }
    }

    /// Newest first; ideas made in the same instant keep the order they came in, newest last-in first.
    private var ideas: [Idea] {
        library.ideas.enumerated()
            .sorted { ($0.element.createdAt, $0.offset) > ($1.element.createdAt, $1.offset) }
            .map(\.element)
    }

    var body: some View {
        let ideas = ideas
        Group {
            if ideas.isEmpty && draft == nil {
                emptyState
            } else {
                listView(ideas)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nightNavy)
        .navigationTitle(Text(.sectionIdeas))
        .modifier(IdeasSubtitle(count: ideas.count, isSample: isSampleSky && !app.isCompact))
        #if os(iOS)
        // iPad keeps the title in the bar, inline; iPhone's is large, as the Library's.
        .navigationBarTitleDisplayMode(app.isCompact ? .large : .inline)
        #endif
        .toolbar {
            if isSampleSky, !app.isCompact {
                ToolbarItem(placement: .primaryAction) {
                    SampleUseMineButton()
                }
                .sharedBackgroundVisibility(.hidden)
            }
            ToolbarItem(placement: .primaryAction) {
                newIdeaButton
            }
            if !app.isCompact {
                ToolbarSpacer(.fixed, placement: .primaryAction)
                ToolbarItem(placement: .primaryAction) {
                    AddButton()
                }
            }
        }
        .sheet(isPresented: compactLookup) {
            if let idea = lookupIdea {
                IdeaLookup(idea: idea.text, style: .sheet, onPick: goToSong)
            }
        }
        .onChange(of: isDraftFocused) { _, focused in
            draftFocusChanged(focused)
        }
        .onChange(of: library.ideas) {
            settleDraft()
        }
        // A saved idea that never shows up (undone before it arrived) doesn't leave its row behind.
        .task(id: draft?.committedID) {
            guard let id = draft?.committedID else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if draft?.committedID == id { draft = nil }
        }
        .onDisappear {
            app.isEditingText = false
            app.selectedIdeaID = nil
        }
    }

    // MARK: - Empty

    private var emptyState: some View {
        ContentUnavailableView {
            Label {
                Text(.ideasEmptyTitle)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            } icon: {
                // Stars not joined yet: nothing charted here yet (docs/design/desk/2026-11-28-app-audit.md, F).
                UnchartedStars()
            }
        } description: {
            // What goes here, before there's anything in it (usability-2, 5).
            Text(.ideasEmptyMessage)
                .foregroundStyle(Color.ink2)
        }
        .accessibilityIdentifier("ideas.empty")
    }

    // MARK: - The list

    private func listView(_ ideas: [Idea]) -> some View {
        ScrollViewReader { proxy in
            table(ideas)
                .modifier(IdeasListStyle(isCompact: app.isCompact))
                .scrollContentBackground(.hidden)
                .animation(Motion.standard, value: ideas.map(\.id))
                .onChange(of: draft?.id) { _, id in
                    // New Idea from a list scrolled down: bring its row into view.
                    if id != nil { withAnimation(Motion.standard.current) { proxy.scrollTo(Self.draftRowID, anchor: .top) } }
                }
                .accessibilityIdentifier("ideas.list")
        }
    }

    @ViewBuilder
    private func table(_ ideas: [Idea]) -> some View {
        #if os(macOS)
        @Bindable var app = app
        List(selection: $app.selectedIdeaID) {
            rows(ideas)
            footer
        }
        .focused($listHasKeyboard)
        // With the list focused, AppKit's table takes plain keys for type-to-select before the Edit menu's
        // Delete sees them, so ⌫ did nothing (as Space didn't in the Library). The list deletes here, as the
        // menu would; Edit > Delete reaches the same through the window's onDeleteCommand.
        .onKeyPress(keys: [.delete, .deleteForward], phases: .down) { _ in
            deleteSelectionFromKeyboard() ? .handled : .ignored
        }
        .onDeleteCommand {
            _ = deleteSelectionFromKeyboard()
        }
        .contextMenu(forSelectionType: String.self) { ids in
            macMenu(ids)
        } primaryAction: { ids in
            // Double click or Return.
            if ids.count == 1, let id = ids.first { open(id) }
        }
        .onAppear { listHasKeyboard = true }
        .onChange(of: app.selectedIdeaID) { _, id in
            if id != nil { listHasKeyboard = true }
        }
        #else
        List {
            rows(ideas)
            footer
        }
        #endif
    }

    /// What the list is and what a tap does (usability-2, 5): the rows don't say where they came from. The
    /// list's last row, plain and unselectable, not a section footer: the audit read a footer's text as
    /// partial Dynamic Type at any font.
    private var footer: some View {
        Text(footerWords)
            .font(.subheadline)
            .foregroundStyle(Color.ink2)
            .padding(.top, 4)
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            #if os(iOS)
            // On the rows' 20pt margins on iPad; iPhone's default already is the rows' 16.
            .listRowInsets(app.isCompact ? nil : IdeasListStyle.rowInsets(isCompact: false))
            #endif
            .accessibilityIdentifier("ideas.footer")
    }

    /// The Mac says Click where iPhone and iPad say Tap.
    private var footerWords: LocalizedStringResource {
        #if os(macOS)
        .ideasFooterClick
        #else
        .ideasFooter
        #endif
    }

    @ViewBuilder
    private func rows(_ ideas: [Idea]) -> some View {
        if let draft, showsDraftRow(draft, among: ideas) {
            IdeaDraftRow(
                text: Binding(get: { draft.text }, set: { self.draft?.text = $0 }),
                isCommitted: draft.isCommitted,
                focus: $isDraftFocused,
                onSubmit: commitDraft,
                onCancel: cancelDraft
            )
            .id(Self.draftRowID)
            .modifier(IdeaRowChrome(isCompact: app.isCompact, isSelected: false))
        }
        ForEach(ideas) { idea in
            IdeaCell(
                idea: idea,
                isSelected: !app.isCompact && app.selectedIdeaID == idea.id,
                isCompact: app.isCompact,
                isLookupPresented: popoverBinding(for: idea.id),
                onOpen: { open(idea.id) },
                onDelete: { delete(idea.id) },
                onPick: goToSong
            )
        }
    }

    // MARK: - New Idea

    private var newIdeaButton: some View {
        Button {
            startDraft()
        } label: {
            Label {
                Text(.ideasNew)
            } icon: {
                Image(systemName: "plus")
            }
        }
        .help(Text(.ideasNew))
        .accessibilityIdentifier("ideas.new")
    }

    private func startDraft() {
        if let draft, !draft.isCommitted {
            isDraftFocused = true
            return
        }
        withAnimation(Motion.standard.current) { draft = Draft() }
    }

    /// Return: the draft is saved. A blank one isn't, and goes away.
    private func commitDraft() {
        guard var current = draft, !current.isCommitted else { return }
        if let idea = actions.newIdea(text: current.text) {
            current.committedID = idea.id
            current.text = idea.text
            draft = current
        } else {
            withAnimation(Motion.standard.current) { draft = nil }
        }
        #if os(macOS)
        listHasKeyboard = true
        #endif
    }

    /// Esc: the draft goes, unsaved.
    private func cancelDraft() {
        guard draft?.isCommitted == false else { return }
        // Dropped first, so the field losing focus has nothing left to keep.
        withAnimation(Motion.standard.current) { draft = nil }
        #if os(macOS)
        listHasKeyboard = true
        #endif
    }

    /// The field takes Space, ⌫ and the plain keys while it has focus; leaving it keeps what was typed.
    private func draftFocusChanged(_ focused: Bool) {
        app.isEditingText = focused
        if !focused { commitDraft() }
    }

    /// Whether the draft's row still shows: not once the idea it saved is in the list, where the saved row
    /// has taken its place.
    private func showsDraftRow(_ draft: Draft, among ideas: [Idea]) -> Bool {
        guard let id = draft.committedID else { return true }
        return !ideas.contains { $0.id == id }
    }

    /// Clears a saved draft once its idea has arrived.
    private func settleDraft() {
        guard let id = draft?.committedID, library.ideas.contains(where: { $0.id == id }) else { return }
        draft = nil
    }

    // MARK: - Go to Song and Delete

    private var lookupIdea: Idea? {
        lookupID.flatMap { id in library.ideas.first { $0.id == id } }
    }

    /// A tap (iPhone, iPad) or a double click or Return (Mac). Beside the keyboard the idea is selected too,
    /// so ⌫ works on it afterwards.
    private func open(_ id: String) {
        if !app.isCompact { app.selectedIdeaID = id }
        lookupID = id
    }

    private var compactLookup: Binding<Bool> {
        Binding(
            get: { app.isCompact && lookupIdea != nil },
            set: { if !$0 { lookupID = nil } }
        )
    }

    /// An idea row's popover, on iPad and the Mac.
    private func popoverBinding(for id: String) -> Binding<Bool> {
        Binding(
            get: { !app.isCompact && lookupID == id },
            set: { if !$0, lookupID == id { lookupID = nil } }
        )
    }

    /// Go to Song's pick: the song on the map. Once the sheet or popover has gone, as the map's own does.
    private func goToSong(_ songID: String) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(app.isCompact ? 320 : 120))
            app.showOnMap(songID)
        }
    }

    private func delete(_ id: String) {
        if app.selectedIdeaID == id { app.selectedIdeaID = nil }
        actions.deleteIdea(id)
    }

    #if os(macOS)
    /// ⌫ in the focused list. False when there's nothing to delete (nothing selected, or a field has focus).
    private func deleteSelectionFromKeyboard() -> Bool {
        guard actions.deletableSelection(in: app) != nil else { return false }
        actions.deleteSelection(in: app)
        return true
    }

    @ViewBuilder
    private func macMenu(_ ids: Set<String>) -> some View {
        if ids.count == 1, let id = ids.first {
            Button {
                open(id)
            } label: {
                Label {
                    Text(.commandGoToSong)
                } icon: {
                    Image(systemName: "magnifyingglass")
                }
            }
        }
        if !ids.isEmpty {
            Button(role: .destructive) {
                for id in ids { delete(id) }
            } label: {
                Label {
                    Text(.commandDelete)
                } icon: {
                    Image(systemName: "trash")
                }
            }
        }
    }
    #endif
}

// MARK: - Rows

/// One saved idea in the list: its row, the iPhone and iPad tap, swipe and context menu, and the popover
/// Go to Song opens from on iPad and the Mac.
private struct IdeaCell: View {
    let idea: Idea
    let isSelected: Bool
    let isCompact: Bool
    let isLookupPresented: Binding<Bool>
    let onOpen: () -> Void
    let onDelete: () -> Void
    let onPick: (String) -> Void

    var body: some View {
        content
            .popover(isPresented: isLookupPresented, arrowEdge: .bottom) {
                IdeaLookup(idea: idea.text, style: .popover, onPick: onPick)
            }
            .modifier(IdeaRowChrome(isCompact: isCompact, isSelected: isSelected))
    }

    private var line: some View {
        IdeaLine(kind: idea.kind) {
            VStack(alignment: .leading, spacing: 2) {
                IdeaText(text: idea.text)
                IdeaSubtitle(idea: idea)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        #if os(iOS)
        Button(action: onOpen) {
            line.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive, action: onDelete) {
                deleteLabel
            }
        }
        .contextMenu {
            Button(action: onOpen) {
                Label {
                    Text(.commandGoToSong)
                } icon: {
                    Image(systemName: "magnifyingglass")
                }
            }
            Button(role: .destructive, action: onDelete) {
                deleteLabel
            }
        }
        .accessibilityInputLabels([Text(verbatim: idea.text)])
        .accessibilityIdentifier("ideas.row.\(idea.id)")
        #else
        line
            .contentShape(Rectangle())
            .accessibilityAction(named: Text(.commandGoToSong), onOpen)
            .accessibilityAction(named: Text(.commandDelete), onDelete)
            .accessibilityIdentifier("ideas.row.\(idea.id)")
        #endif
    }

    private var deleteLabel: some View {
        Label {
            Text(.commandDelete)
        } icon: {
            Image(systemName: "trash")
        }
    }
}

/// New Idea's row: a note's glyph and a focused field, laid out as a saved row so the saved one lands on it.
/// Once saved it's a plain row of the same words, until the library's copy replaces it.
private struct IdeaDraftRow: View {
    @Binding var text: String
    let isCommitted: Bool
    var focus: FocusState<Bool>.Binding
    let onSubmit: () -> Void
    let onCancel: () -> Void

    var body: some View {
        if isCommitted {
            IdeaLine(kind: .note) {
                IdeaText(text: text)
            }
        } else {
            IdeaLine(kind: .note) {
                field
            }
            .task {
                // The row has to be in the list before the field can take focus.
                try? await Task.sleep(for: .milliseconds(100))
                focus.wrappedValue = true
            }
        }
    }

    private var field: some View {
        TextField(text: $text, prompt: Text(.ideasNew)) {
            Text(.ideasNew)
        }
        #if os(macOS)
        .textFieldStyle(.plain)
        .onExitCommand(perform: onCancel)
        #else
        .onKeyPress(.escape) {
            onCancel()
            return .handled
        }
        #endif
        .focused(focus)
        .submitLabel(.done)
        .onSubmit(onSubmit)
        // The field's label doesn't reach VoiceOver or Voice Control on iOS (the 1.1 walk): said again here.
        .accessibilityLabel(Text(.ideasNew))
        .accessibilityIdentifier("ideas.field")
    }
}

/// The list's row look, by device: iPhone's and iPad's rows are clear on the night, with 16pt margins on
/// iPhone and 20 on iPad (no `surface1` card on iPad: the app audit, 2026-11-28, finding 14). iPad's
/// selected row is `surface3`, since the system's selection would be the tint. The Mac's rows are the
/// system's, with the user's accent for the selection.
private struct IdeaRowChrome: ViewModifier {
    let isCompact: Bool
    let isSelected: Bool

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .listRowBackground(isSelected ? Color.surface3 : Color.clear)
            .listRowInsets(IdeasListStyle.rowInsets(isCompact: isCompact))
            .listRowSeparatorTint(Color.hairline)
        #else
        content
            .listRowSeparatorTint(Color.hairline)
        #endif
    }
}

/// The glyph column and the words, at least 52pt tall: the one layout a saved idea and a draft share.
private struct IdeaLine<Content: View>: View {
    let kind: Idea.Kind
    let content: Content

    @Environment(\.backgroundProminence) private var prominence
    @ScaledMetric(relativeTo: .body) private var glyphSize: CGFloat = 17
    @ScaledMetric(relativeTo: .body) private var glyphColumn: CGFloat = 24

    init(kind: Idea.Kind, @ViewBuilder content: () -> Content) {
        self.kind = kind
        self.content = content()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: kind.systemImage)
                .font(.system(size: glyphSize))
                // `ink3`: the words lead (desk 2026-11-17-whole-app, item 13). It doesn't read on the Mac's
                // accent-coloured selection, so white there.
                .foregroundStyle(prominence == .increased ? Color.white.opacity(0.85) : Color.ink3)
                .frame(width: glyphColumn)
                .accessibilityHidden(true)
            content
                // One weight for every kind; the subtitle says which kind it is.
                .font(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 52)
    }
}

/// What kind of idea, and when it was jotted: "Artist · Nov 15", caption in `ink2`.
private struct IdeaSubtitle: View {
    let idea: Idea

    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        Text(.ideasRowSubtitle(idea.kind.title, idea.createdAt.formatted(.dateTime.month(.abbreviated).day())))
            .font(.caption)
            .foregroundStyle(prominence == .increased ? Color.white.opacity(0.7) : Color.ink2)
            .lineLimit(1)
    }
}

/// An idea's words: the user's own, so up to three lines (all of them at accessibility sizes).
private struct IdeaText: View {
    let text: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Text(verbatim: text)
            .foregroundStyle(.primary)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 3)
            .multilineTextAlignment(.leading)
    }
}

extension Idea.Kind {
    /// "Artist", "Note", "Song to Find": the row's subtitle.
    var title: String {
        switch self {
        case .artist: String(localized: .ideasKindArtist)
        case .note: String(localized: .ideasKindNote)
        case .unresolved: String(localized: .ideasKindUnresolved)
        }
    }

    /// An artist `person`, a note `text.quote`, an unresolved song line `magnifyingglass`: a song still to
    /// find, not an error (usability-2, 5; pass 1 took "?" out of the app).
    var systemImage: String {
        switch self {
        case .artist: "person"
        case .note: "text.quote"
        case .unresolved: "magnifyingglass"
        }
    }
}

// MARK: - Style

/// `.plain` on iPhone and iPad, so the rows sit on the night, and `.inset` on the Mac, with no alternating
/// rows.
private struct IdeasListStyle: ViewModifier {
    let isCompact: Bool

    func body(content: Content) -> some View {
        #if os(macOS)
        content
            .listStyle(.inset)
            .alternatingRowBackgrounds(.disabled)
        #else
        content.listStyle(.plain)
        #endif
    }

    /// The page's margins: 16pt on iPhone, 20 on iPad (art-bar rule 2).
    static func rowInsets(isCompact: Bool) -> EdgeInsets {
        let side: CGFloat = isCompact ? 16 : 20
        return EdgeInsets(top: 4, leading: side, bottom: 4, trailing: side)
    }
}

/// "7 ideas" under the title, left out while there are none.
private struct IdeasSubtitle: ViewModifier {
    let count: Int
    /// A root showing the sample sky: "Sample sky" in place of the count.
    var isSample = false

    func body(content: Content) -> some View {
        if isSample {
            content.sampleSkySubtitle(true)
        } else if count > 0 {
            content.navigationSubtitle(Text(.ideasCount(count)))
        } else {
            content
        }
    }
}
