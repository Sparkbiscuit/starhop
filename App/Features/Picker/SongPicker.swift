import StarhopCore
import StarhopStore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The Song Picker (docs/design/m1-screens.md, Adding a transition): one sheet for "After Wasted", "Before
/// Wasted" and "Add to Friday Late". Present it with `.songPicker(_:)` and a `SongPickerRequest`.
///
/// With nothing typed it lists the library under "Best Matches", ordered by how well each song mixes with
/// the song in question (`NextSongRanking`: tempo first, then key, songs missing either last), with that
/// song's key and tempo on the section header so the chips have something to compare against. With a
/// query it's Go to Song's search (`GoToSongSearch`: titles, then artists; a key or a tempo goes first)
/// under "Library". A pair that's already saved in the picker's direction shows "Saved" and its chips go
/// neutral; picking it opens that transition rather than making another.
///
/// It never writes: a pick calls the request's `onPick`. In `.addToSet` the sheet stays open, each tap
/// adds a song and checks its row, and a song in the set already is checked and does nothing when tapped.
/// There the list is ranked from the set's last song as it was when the picker opened, and stays put as
/// songs go in, so a row never moves under a finger.
///
/// - iPhone: a `.large` sheet with a navigation bar (Cancel, and Done when adding to a set) and the search
///   field in its drawer, not focused, so the best matches show. After a pick in `.next` or `.before` the
///   sheet pushes the request's `destination` (the transition editor) when there is one.
/// - iPad: the same content in a form sheet.
/// - Mac: a 480×560 sheet built like Go to Song's popover: title, then the search field focused, the first
///   row highlighted, Up and Down move the highlight, Return picks it, Esc cancels, ⌘F focuses the field.
///
/// Reads songs and the graph from `LibraryModel`; the set (name and songs) once, from its database, when
/// the picker opens.
struct SongPicker: View {
    let request: SongPickerRequest

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    /// What's worked out once and kept: the set, and the rows for the last inputs.
    @State private var memo = Memo()
    /// `.addToSet`: songs tapped since the sheet opened, checked at once rather than when the store catches up.
    @State private var added: Set<String> = []
    /// `.next` and `.before`: a pick is on its way, so a second tap on the closing sheet does nothing.
    @State private var didPick = false
    /// The Mac's highlighted row, an index into the rows: the one Return picks.
    @State private var highlight: Int? = 0
    #if os(iOS)
    @State private var path: [PushedTransition] = []
    #else
    @FocusState private var isFieldFocused: Bool
    #endif

    // MARK: - What's shown

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The set an `.addToSet` picker adds to, read once when it first draws.
    private var setlist: Setlist? {
        guard case let .addToSet(setID) = request.mode else { return nil }
        if !memo.isSetLoaded {
            memo.setlist = library.setlist(setID)
            memo.isSetLoaded = true
        }
        return memo.setlist
    }

    /// The song the ranking and the chips compare against, and which way: the base song, or a set's last.
    private var reference: (song: Song?, direction: NextSongRanking.Direction) {
        switch request.mode {
        case let .next(from): (library.song(from), .next)
        case let .before(to): (library.song(to), .before)
        case .addToSet: (setlist?.items.last.flatMap { library.song($0.songID) }, .next)
        }
    }

    private var isInSet: Set<String> {
        Set(setlist?.songIDs ?? []).union(added)
    }

    private struct Row: Identifiable {
        let song: Song
        /// The transition already saved between this song and the one in question, in the picker's direction.
        let saved: StarhopCore.Transition?

        var id: String { song.id }
    }

    private struct RowsKey: Hashable {
        let query: String
        let revision: Int
        let referenceID: String?
        let excluded: Set<String>
    }

    @MainActor
    private final class Memo {
        var isSetLoaded = false
        var setlist: Setlist?
        var key: RowsKey?
        var rows: [Row] = []
    }

    /// Every row, top to bottom. Worked out again only when the query, the library or the request changes,
    /// not on every redraw (Up and Down redraw the whole sheet).
    private func rows() -> [Row] {
        let reference = reference
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = RowsKey(
            query: trimmed, revision: library.revision, referenceID: reference.song?.id, excluded: request.excluded
        )
        if memo.key == key { return memo.rows }
        let pool = library.songs.filter { $0.id != request.songID && !request.excluded.contains($0.id) }
        let songs = trimmed.isEmpty
            ? NextSongRanking.ranked(pool, relativeTo: reference.song, direction: reference.direction)
            : GoToSongSearch.results(pool, query: trimmed)
        let saved: [String: StarhopCore.Transition] = request.songID.map {
            NextSongRanking.saved(in: library.graph, relativeTo: $0, direction: reference.direction)
        } ?? [:]
        let rows = songs.map { Row(song: $0, saved: saved[$0.id]) }
        memo.key = key
        memo.rows = rows
        return rows
    }

    private var title: LocalizedStringResource {
        let name = request.songID.flatMap { library.song($0) }?.display.title ?? ""
        return switch request.mode {
        case .next: .pickerTitleAfter(name)
        case .before: .pickerTitleBefore(name)
        case .addToSet: .pickerTitleAddTo(setlist?.name ?? "")
        }
    }

    // MARK: - Body

    var body: some View {
        let rows = rows()
        Group {
            #if os(iOS)
            phone(rows)
            #else
            mac(rows)
            #endif
        }
        .onAppear { app.isEditingText = true }
        .onDisappear { app.isEditingText = false }
    }

    // MARK: - iPhone and iPad

    #if os(iOS)
    /// What a pick in `.next` or `.before` pushes: the transition it made or found.
    private struct PushedTransition: Hashable {
        let transitionID: String
    }

    private func phone(_ rows: [Row]) -> some View {
        NavigationStack(path: $path) {
            list(rows)
                .navigationTitle(Text(title))
                .navigationBarTitleDisplayMode(.inline)
                .searchable(
                    text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(.mapGoToPrompt)
                )
                .accessibilityIdentifier("picker.search")
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit(of: .search) { pickFirst(rows) }
                .toolbar {
                    // Adding to a set adds on every tap, so it has one way out, Done; a Cancel beside it
                    // read as "discard what I added" (the M1 gate).
                    if !request.isAddingToSet {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .cancel) { dismiss() }
                        }
                    }
                    if request.isAddingToSet {
                        // Not `.confirmationAction`: its prominent fill in the app's gold would carry white.
                        ToolbarItem(placement: .primaryAction) {
                            Button { dismiss() } label: { Text(.actionDone) }
                        }
                    }
                }
                .navigationDestination(for: PushedTransition.self) { pushed in
                    if let destination = request.destination {
                        destination(pushed.transitionID)
                            .navigationBarBackButtonHidden(true)
                            .toolbar {
                                ToolbarItem(placement: .primaryAction) {
                                    Button { dismiss() } label: { Text(.actionDone) }
                                }
                            }
                    }
                }
        }
    }
    #endif

    // MARK: - Mac

    #if os(macOS)
    private func mac(_ rows: [Row]) -> some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 10)
                .accessibilityAddTraits(.isHeader)
            TextField(text: $query, prompt: Text(.mapGoToPrompt)) {
                Text(.mapGoToPrompt)
            }
            .textFieldStyle(.roundedBorder)
            .controlSize(.large)
            .autocorrectionDisabled()
            .focused($isFieldFocused)
            .accessibilityIdentifier("picker.search")
            .onSubmit { pickHighlighted(rows) }
            .onKeyPress(.downArrow) { moveHighlight(by: 1, in: rows) }
            .onKeyPress(.upArrow) { moveHighlight(by: -1, in: rows) }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
            Divider()
            list(rows)
            Divider()
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                if request.isAddingToSet {
                    // One way out when every pick has already been added: Done, which Esc presses too.
                    // Return picks the highlighted row, so Done isn't the default button.
                    Button { dismiss() } label: { Text(.actionDone) }
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button(role: .cancel) { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            }
            .buttonStyle(.glass)
            .padding(12)
        }
        .frame(width: 480, height: 560)
        .background {
            // ⌘F puts the cursor back in the field.
            Button { isFieldFocused = true } label: { Text(.mapGoToPrompt) }
                .keyboardShortcut("f", modifiers: .command)
                .frame(width: 0, height: 0)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onAppear { isFieldFocused = true }
        .onChange(of: query) { highlight = 0 }
    }

    /// Up and Down: the highlight moves one row and stops at the ends.
    private func moveHighlight(by step: Int, in rows: [Row]) -> KeyPress.Result {
        guard !rows.isEmpty else { return .ignored }
        let current = highlight ?? 0
        highlight = min(max(current + step, 0), rows.count - 1)
        return .handled
    }

    /// Return: the highlighted row. Adding to a set, the highlight then moves on, so Return again adds the
    /// next song.
    private func pickHighlighted(_ rows: [Row]) {
        guard let index = highlight, rows.indices.contains(index) else { return }
        pick(rows[index])
        if request.isAddingToSet { highlight = min(index + 1, rows.count - 1) }
    }
    #endif

    // MARK: - The list

    private func list(_ rows: [Row]) -> some View {
        let reference = reference
        let ranked = !isSearching && reference.song != nil
        let inSet = isInSet
        return ScrollViewReader { proxy in
            List {
                if !rows.isEmpty {
                    Section {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            PickerRow(
                                song: row.song,
                                reference: reference.song,
                                direction: reference.direction,
                                saved: row.saved,
                                showsSetState: request.isAddingToSet,
                                isInSet: inSet.contains(row.song.id),
                                isHighlighted: isHighlighted(index),
                                onPick: { pick(row) }
                            )
                            .listRowBackground(HighlightFill(isOn: isHighlighted(index)))
                            #if os(iOS)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                            #endif
                            .listRowSeparatorTint(.hairline)
                        }
                    } header: {
                        header(ranked: ranked, reference: reference.song)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.nightNavy)
            .onChange(of: highlight) { _, index in
                // Up and Down keep the highlighted row in view.
                if let index, rows.indices.contains(index) { proxy.scrollTo(rows[index].id) }
            }
        }
        .overlay {
            if rows.isEmpty {
                if isSearching {
                    ContentUnavailableView.search(text: query.trimmingCharacters(in: .whitespacesAndNewlines))
                } else {
                    emptyLibrary
                }
            }
        }
    }

    /// The Mac highlights the row Return takes; touch has no highlight.
    private func isHighlighted(_ index: Int) -> Bool {
        #if os(macOS)
        highlight == index
        #else
        false
        #endif
    }

    private var emptyLibrary: some View {
        ContentUnavailableView {
            Label {
                Text(.pickerEmptyTitle)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            } icon: {
                Image(systemName: AppSection.library.systemImage)
                    .foregroundStyle(.ink3)
            }
        }
    }

    /// "Best Matches" with the song they're matched to on the trailing side, in the rows' own columns.
    /// Searching, or with nothing to match to (an empty set), it's "Library" alone.
    private func header(ranked: Bool, reference: Song?) -> some View {
        HStack(spacing: 8) {
            Text(ranked ? .pickerSectionBest : .sectionLibrary)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.ink2)
                .textCase(nil)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if ranked, let reference {
                PickerReference(song: reference)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Picking

    /// Return in the search field on iPhone and iPad: the first song the search found that isn't taken.
    private func pickFirst(_ rows: [Row]) {
        guard isSearching else { return }
        let inSet = isInSet
        if let first = rows.first(where: { !inSet.contains($0.song.id) }) { pick(first) }
    }

    private func pick(_ row: Row) {
        switch request.mode {
        case let .next(from):
            finishPick(row, transitionID: row.saved?.id ?? TransitionID.make(from: from, to: row.song.id, kind: .transition))
        case let .before(to):
            finishPick(row, transitionID: row.saved?.id ?? TransitionID.make(from: row.song.id, to: to, kind: .transition))
        case .addToSet:
            guard !isInSet.contains(row.song.id) else { return }
            PickerHaptics.lightImpact()
            withAnimation(Motion.standard.current) { _ = added.insert(row.song.id) }
            request.onPick(row.song.id)
            #if os(macOS)
            // A click leaves the field; Up, Down and Return work from it.
            isFieldFocused = true
            #endif
        }
    }

    /// A transition goes in (a light tap, unless it was saved already); then on iPhone the editor is pushed
    /// in place when the request has one, and anywhere else the sheet closes.
    private func finishPick(_ row: Row, transitionID: String) {
        guard !didPick else { return }
        didPick = true
        if row.saved == nil { PickerHaptics.lightImpact() }
        request.onPick(row.song.id)
        #if os(iOS)
        if app.isCompact, request.destination != nil {
            path.append(PushedTransition(transitionID: transitionID))
            return
        }
        #endif
        dismiss()
    }
}

// MARK: - Rows

/// One song in the picker (docs/design/m1-screens.md, PickerRow): the art, which plays the preview, then
/// the title and artists and, under them, how the pair mixes (RelationChips, neutral with "Saved" once the
/// pair is saved), then the key badge and BPM in the Library's columns. At least 60pt tall. Adding to a set,
/// a gold check at the end marks a song that's in the set. Past the largest standard text size the badge and
/// BPM move under the artists, as the Library's rows do.
private struct PickerRow: View {
    let song: Song
    /// The song the chips compare with; nil when there's nothing to compare with (an empty set).
    let reference: Song?
    let direction: NextSongRanking.Direction
    let saved: StarhopCore.Transition?
    let showsSetState: Bool
    let isInSet: Bool
    let isHighlighted: Bool
    let onPick: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var keyColumn: CGFloat = 40
    @ScaledMetric(relativeTo: .subheadline) private var bpmColumn: CGFloat = 48
    @ScaledMetric(relativeTo: .body) private var checkColumn: CGFloat = 24
    /// The chips' line keeps its height on a row that has none (a song with no key or tempo), so rows
    /// don't differ in height.
    @ScaledMetric(relativeTo: .caption2) private var chipsHeight: CGFloat = 18
    /// The least room the names need before the columns give way to the stacked layout.
    @ScaledMetric(relativeTo: .body) private var namesMinimum: CGFloat = 120

    var body: some View {
        HStack(alignment: dynamicTypeSize.isAccessibilitySize ? .top : .center, spacing: 12) {
            PreviewButton(song: song, style: .artwork, artSize: 44)
            Button(action: onPick) {
                ViewThatFits(in: .horizontal) {
                    columns
                    stacked
                }
                // The row's full height picks the song, not just the lines of text.
                .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
                .contentShape(Rectangle())
                // The row keeps its own colours rather than the button's tint.
                .foregroundStyle(Color.primary)
            }
            .buttonStyle(.plain)
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            .accessibilityLabel(Text(verbatim: spokenLabel))
            .accessibilityAddTraits(isHighlighted ? .isSelected : [])
            .accessibilityIdentifier("picker.row.\(song.id)")
        }
        .frame(minHeight: 60)
    }

    // MARK: Layouts

    /// The title and artists over the chips' line.
    private func names(wrapping: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: song.display.title)
                .font(.body)
                .foregroundStyle(.primary)
                .lineLimit(wrapping ? nil : 1)
            Text(verbatim: song.display.artists)
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(wrapping ? nil : 1)
            if let reference {
                relation(reference, wrapping: wrapping)
                    .padding(.top, 1)
            }
        }
    }

    private var columns: some View {
        HStack(spacing: 8) {
            names(wrapping: false)
                .frame(minWidth: 0, idealWidth: namesMinimum, maxWidth: .infinity, alignment: .leading)
            KeyBadge(song.effectiveKey)
                .frame(width: keyColumn, alignment: .trailing)
            BPMText(song.effectiveBPM)
                .font(.subheadline)
                .frame(width: bpmColumn, alignment: .trailing)
            if showsSetState {
                setMark
            }
        }
    }

    /// Accessibility sizes: names over the badge and BPM, wrapping instead of truncating.
    private var stacked: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                names(wrapping: true)
                HStack(spacing: 12) {
                    KeyBadge(song.effectiveKey)
                    BPMText(song.effectiveBPM)
                        .font(.subheadline)
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showsSetState {
                setMark
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The chips for the pair in the picker's direction, then "Saved" once the pair is a transition. Where
    /// the names' column is too narrow for them side by side (a large text size), "Saved" goes under them
    /// rather than the chips running into the key badge.
    private func relation(_ reference: Song, wrapping: Bool) -> some View {
        let isSaved = saved != nil
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                chips(reference, isSaved: isSaved, wrapping: wrapping)
                if isSaved { savedMark }
            }
            VStack(alignment: .leading, spacing: 4) {
                chips(reference, isSaved: isSaved, wrapping: wrapping)
                if isSaved { savedMark }
            }
        }
        .frame(minHeight: chipsHeight, alignment: .leading)
    }

    @ViewBuilder
    private func chips(_ reference: Song, isSaved: Bool, wrapping: Bool) -> some View {
        switch direction {
        case .next: RelationChips(from: reference, to: song, proven: isSaved, wraps: wrapping)
        case .before: RelationChips(from: song, to: reference, proven: isSaved, wraps: wrapping)
        }
    }

    private var savedMark: some View {
        HStack(spacing: 3) {
            Image(systemName: "link")
                .font(.system(size: 11, weight: .semibold))
            Text(.pickerSaved)
                .font(.caption)
                .lineLimit(1)
        }
        .foregroundStyle(.ink2)
        .fixedSize()
    }

    /// Adding to a set: room for the check on every row, so the columns line up whether it's there or not.
    /// The glyph swaps with the symbol replace; an unchecked row's is clear.
    private var setMark: some View {
        Image(systemName: isInSet ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(isInSet ? Color.goldText : Color.clear)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: checkColumn)
            .accessibilityHidden(true)
    }

    // MARK: Spoken

    /// "Ritual, Tiësto, Jonas Blue & Rita Ora. 2B, F sharp major. 115 BPM. Clash, up 2.7 percent. Saved."
    private var spokenLabel: String {
        var parts = [
            song.display.title + ", " + song.display.artists,
            KeyName.accessibilityLabel(song.effectiveKey),
            BPMText.accessibilityLabel(song.effectiveBPM),
        ]
        if let reference {
            let (from, to) = direction == .next ? (reference, song) : (song, reference)
            let relation = RelationChips.accessibilityLabel(
                key: Camelot.keyRelation(from.effectiveKey, to.effectiveKey),
                tempo: Camelot.tempoRelation(from.effectiveBPM, to.effectiveBPM)
            )
            if !relation.isEmpty { parts.append(relation.prefix(1).uppercased() + relation.dropFirst()) }
        }
        if saved != nil { parts.append(String(localized: .pickerSaved)) }
        if isInSet { parts.append(String(localized: .pickerInSet)) }
        return parts.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
    }
}

/// The song a "Best Matches" list is matched to: its key badge and tempo, in the rows' own columns.
private struct PickerReference: View {
    let song: Song

    @ScaledMetric(relativeTo: .footnote) private var keyColumn: CGFloat = 40
    @ScaledMetric(relativeTo: .subheadline) private var bpmColumn: CGFloat = 48

    var body: some View {
        HStack(spacing: 8) {
            KeyBadge(song.effectiveKey, size: .small)
                .frame(width: keyColumn, alignment: .trailing)
            BPMText(song.effectiveBPM)
                .font(.subheadline)
                .frame(width: bpmColumn, alignment: .trailing)
        }
    }
}

/// A row's background: the night showing through, or on the Mac the highlighted row's `surface3`, inset
/// with rounded corners as its own lists draw a selection. iPhone and iPad have no highlight.
private struct HighlightFill: View {
    let isOn: Bool

    var body: some View {
        if isOn {
            #if os(macOS)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.surface3)
                .padding(.horizontal, 6)
            #else
            Color.surface3
            #endif
        } else {
            Color.clear
        }
    }
}

/// A light tap when a song goes in, on iPhone and iPad. The Mac has none to give.
@MainActor
private enum PickerHaptics {
    static func lightImpact() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }
}

// MARK: - Previews

#if DEBUG
/// A made-up library in memory for the previews: four songs, one saved transition, one set.
@MainActor
private enum PickerPreviewData {
    static let setID = "preview-set"

    static func library() -> LibraryModel {
        let database = try! StarhopDatabase.inMemory()
        let songs = PreviewSamples.songs + [PreviewSamples.noPreview]
        for song in songs { try? database.songs.save(song) }
        try? database.transitions.save(
            StarhopCore.Transition(from: songs[0].id, to: songs[1].id, rating: Rating(3), status: .tested)
        )
        try? database.setlists.save(
            Setlist(id: setID, name: "Friday Late", items: [SetItem(songID: songs[0].id), SetItem(songID: songs[2].id)])
        )
        return LibraryModel(database: database)
    }

    static func picker(_ mode: SongPickerRequest.Mode, library: LibraryModel) -> some View {
        SongPicker(request: SongPickerRequest(mode) { _ in })
            .environment(library)
            .environment(AppModel())
            .environment(PreviewPlayer())
    }
}

#Preview("After, dark") {
    PickerPreviewData.picker(.next(from: PreviewSamples.songs[0].id), library: PickerPreviewData.library())
        .preferredColorScheme(.dark)
}

#Preview("Before, light") {
    PickerPreviewData.picker(.before(to: PreviewSamples.songs[1].id), library: PickerPreviewData.library())
        .preferredColorScheme(.light)
}

#Preview("Add to set, dark") {
    PickerPreviewData.picker(.addToSet(setID: PickerPreviewData.setID), library: PickerPreviewData.library())
        .preferredColorScheme(.dark)
}
#endif
