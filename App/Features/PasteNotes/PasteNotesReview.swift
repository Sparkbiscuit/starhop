import StarhopCore
import SwiftUI

/// The review page of Paste Notes: one row for each line of the notes with what it matched, then the
/// transitions the notes make, then the lines skipped as a title. Only reads; a change goes back to the
/// model through `onChoose`, and `onSearch` opens the search page for a line.
struct NotesReview: View {
    let parsed: ParsedNotes
    let rows: [String: NoteRow]
    /// Read Screenshots' switch, at the top of Transitions: link the songs one to the next, as ideas. Nil
    /// for notes, which say their own links.
    var linkInOrder: Binding<Bool>? = nil
    /// "Make a set from these songs", at the top of Songs (1.1.1): Import makes a set of them too, in the order
    /// read. Paste Notes and Read Screenshots alike.
    var makesSet: Binding<Bool>? = nil
    let onChoose: (NoteChoice, String) -> Void
    let onSearch: (String) -> Void

    /// Link Them in Order's row, for scrolling to it.
    private static let linkInOrderID = "pasteNotes.linkInOrder"

    var body: some View {
        #if DEBUG
        // `-StarhopPasteNotesScroll transitions` (the store screenshots, and Read Screenshots' review): the list scrolls
        // to its Transitions, from Link Them in Order where Read Screenshots has it, else from the first link.
        // `song:<n>` scrolls the nth song's row (from 0) to the top of the list, which rests it just under the pinned
        // Songs header, so no half row shows under the header. (The list can't scroll past its end, so a row too far down
        // stops short of the top, mid-row; pick one the list can reach.) It scrolls once the review is up, and again
        // once every line has its match: a row grows as its match lands, which moved the list off where it was put.
        let isMatched = parsed.refs.allSatisfy { rows[$0.id] != nil }
        ScrollViewReader { proxy in
            list
                .task(id: parsed.links.last?.id) {
                    guard TakeDirector.selected?.name == .paste, let last = parsed.links.last else { return }
                    withAnimation(Motion.standard.current) { proxy.scrollTo(last.id, anchor: .bottom) }
                }
                .task(id: isMatched) {
                    guard let value = DebugFlags.string("StarhopPasteNotesScroll") else { return }
                    try? await Task.sleep(for: .milliseconds(1500))
                    guard !Task.isCancelled else { return }
                    if value == "transitions" {
                        if linkInOrder != nil {
                            proxy.scrollTo(Self.linkInOrderID, anchor: .top)
                        } else if let first = parsed.links.first {
                            proxy.scrollTo(first.id, anchor: .top)
                        }
                    } else if value.hasPrefix("song:"), let n = Int(value.dropFirst(5)), parsed.refs.indices.contains(n) {
                        proxy.scrollTo(parsed.refs[n].id, anchor: .top)
                    }
                }
        }
        #else
        list
        #endif
    }

    private var list: some View {
        List {
            Section {
                if let makesSet {
                    Toggle(isOn: makesSet) {
                        Text(.pasteNotesMakeSet)
                            .font(.body)
                            .foregroundStyle(.primary)
                    }
                    .tint(.starGold)
                    .noteListRow()
                    .accessibilityIdentifier("pasteNotes.makeSet")
                }
                ForEach(parsed.refs) { reference in
                    NoteReviewRow(
                        reference: reference,
                        row: rows[reference.id],
                        onChoose: { onChoose($0, reference.id) },
                        onSearch: { onSearch(reference.id) }
                    )
                    .noteListRow()
                    .id(reference.id)
                }
            } header: {
                header(.pasteNotesSectionSongs)
            }
            if !parsed.links.isEmpty || linkInOrder != nil {
                Section {
                    if let linkInOrder {
                        Toggle(isOn: linkInOrder) {
                            Text(.screenshotsLinkInOrder)
                                .font(.body)
                                .foregroundStyle(.primary)
                        }
                        .tint(.starGold)
                        .noteListRow()
                        .accessibilityIdentifier("pasteNotes.linkInOrder")
                        .id(Self.linkInOrderID)
                    }
                    ForEach(parsed.links) { link in
                        NoteLinkRow(link: link, from: end(link.from), into: end(link.to))
                            .noteListRow()
                            .id(link.id)
                    }
                } header: {
                    header(.pasteNotesSectionTransitions)
                }
            }
            if !parsed.skipped.isEmpty {
                Section {
                    ForEach(Array(parsed.skipped.enumerated()), id: \.offset) { _, skipped in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: skipped.text)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(.pasteNotesSkippedReason)
                                .font(.caption)
                                .foregroundStyle(.ink2)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        .noteListRow()
                    }
                } header: {
                    header(.pasteNotesSectionSkipped)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
    }

    private func header(_ title: LocalizedStringResource) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.ink2)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
            .nightListHeader()
    }

    /// What a transition's end is called, and whether it's a song.
    private func end(_ referenceID: String) -> NoteLinkRow.End {
        let raw = parsed.ref(referenceID)?.raw ?? ""
        guard let row = rows[referenceID] else { return NoteLinkRow.End(title: raw, songKey: nil, isPending: true) }
        return NoteLinkRow.End(title: row.title, songKey: row.songKey, isPending: false)
    }
}

private extension View {
    /// A review row on the night, with the app's hairline between rows.
    func noteListRow() -> some View {
        listRowBackground(Color.clear)
            #if os(iOS)
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
            #endif
            .listRowSeparatorTint(.hairline)
    }
}

// MARK: - A line and its match

/// One line of the notes: what was typed, and under it what it matched, which a tap changes through a menu.
/// The match is the cover, the title, the artists and one word about it (In library, Apple Music, New song,
/// Check this one, Idea, Skipped) with a small glyph, so the state is never colour alone.
private struct NoteReviewRow: View {
    let reference: ParsedNotes.Reference
    let row: NoteRow?
    let onChoose: (NoteChoice) -> Void
    let onSearch: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var wraps: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // The person's own line: two lines, and it may end there; its match below reads whole.
            Text(verbatim: reference.raw)
                .font(.caption)
                .foregroundStyle(.ink2)
                .lineLimit(wraps ? nil : 2)
            if let row {
                Menu {
                    menu(for: row)
                } label: {
                    match(row)
                }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityHint(Text(.pasteNotesMenuChoose))
                // Voice Control answers to the match's title, as the row shows it.
                .accessibilityInputLabels([Text(verbatim: row.title)])
                .accessibilityIdentifier("pasteNotes.row.\(reference.id)")
            } else {
                pending
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The match

    private func match(_ row: NoteRow) -> some View {
        HStack(spacing: 12) {
            NoteCover(choice: row.choice, size: 44)
            // Below accessibility sizes the title and the artists take one line each and end in "…" (N8); at them
            // the title wraps whole and the artists take two lines or none (docs/design/whole-names.md, N8). With
            // no artists (an idea, a song typed without one) the word sits right under the title.
            VStack(alignment: .leading, spacing: 2) {
                if wraps {
                    WholeTitle(row.title)
                        .foregroundStyle(.primary)
                    if !row.artists.isEmpty {
                        WholeCredit(row.artists, font: .subheadline)
                            .foregroundStyle(.ink2)
                    }
                } else {
                    Text(verbatim: row.title)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    if !row.artists.isEmpty {
                        Text(verbatim: row.artists)
                            .font(.subheadline)
                            .foregroundStyle(.ink2)
                            .lineLimit(1)
                    }
                }
                status(row)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.up.chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.ink3)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken(row)))
    }

    /// The row's word, with its glyph, in the row's colour: gold only for the one that needs a look.
    private func status(_ row: NoteRow) -> some View {
        let (symbol, words, tint) = Self.status(of: row)
        return HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.caption2.weight(.semibold))
            Text(words)
        }
        .font(.caption)
        .foregroundStyle(tint)
        .lineLimit(1)
    }

    private static func status(of row: NoteRow) -> (String, LocalizedStringResource, Color) {
        if row.searchFailed, !row.choice.isFound, row.choice != .skip {
            return ("wifi.exclamationmark", .pasteNotesRowSearchFailed, .ink2)
        }
        return switch row.choice {
        case .library: ("checkmark", .appleMusicImportInLibrary, .ink2)
        case .catalog where row.confidence == .exact: ("plus", .jotAppleMusic, .ink2)
        // A warning, so the warning colour, not gold (desk 2026-11-17-imports, should-fix 2).
        case .catalog: ("exclamationmark.triangle", .pasteNotesRowCheck, .bandTrick)
        case .typed: ("plus", .jotNewSongBadge, .ink2)
        case .idea: ("lightbulb", .mapStatusIdea, .ink2)
        case .skip: ("xmark", .pasteNotesRowSkipped, .ink2)
        }
    }

    /// What VoiceOver says: the title, the artists, and the word.
    private func spoken(_ row: NoteRow) -> String {
        let (_, words, _) = Self.status(of: row)
        let status = String(localized: words)
        return [row.title, row.artists, status].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private var pending: some View {
        HStack(spacing: 12) {
            NoteCover(choice: nil, size: 44)
            Text(.pasteNotesRowMatching)
                .font(.subheadline)
                .foregroundStyle(.ink2)
            Spacer(minLength: 0)
            ProgressView()
                .controlSize(.small)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    // MARK: The menu

    @ViewBuilder
    private func menu(for row: NoteRow) -> some View {
        ForEach(Array(row.alternatives.enumerated()), id: \.offset) { _, alternative in
            Button {
                onChoose(alternative)
            } label: {
                if row.choice.isSame(as: alternative) {
                    Label { Text(verbatim: Self.name(of: alternative)) } icon: { Image(systemName: "checkmark") }
                } else {
                    Text(verbatim: Self.name(of: alternative))
                }
            }
        }
        if !row.alternatives.isEmpty { Divider() }
        Button(action: onSearch) {
            Label { Text(.pasteNotesMenuSearch) } icon: { Image(systemName: "magnifyingglass") }
        }
        Divider()
        choiceButton(.typed, in: row, title: .pasteNotesMenuTyped, symbol: "plus")
        choiceButton(.idea, in: row, title: .pasteNotesMenuIdea, symbol: "lightbulb")
        choiceButton(.skip, in: row, title: .pasteNotesMenuSkip, symbol: "xmark")
    }

    private func choiceButton(_ choice: NoteChoice, in row: NoteRow, title: LocalizedStringResource, symbol: String) -> some View {
        Button {
            onChoose(choice)
        } label: {
            Label { Text(title) } icon: { Image(systemName: row.choice.isSame(as: choice) ? "checkmark" : symbol) }
        }
    }

    /// "Title, Artists" for a menu item.
    private static func name(of choice: NoteChoice) -> String {
        switch choice {
        case let .library(song): [song.title, song.artist].filter { !$0.isEmpty }.joined(separator: ", ")
        case let .catalog(candidate): [candidate.title, candidate.artist].filter { !$0.isEmpty }.joined(separator: ", ")
        case .typed, .idea, .skip: ""
        }
    }
}

/// A match's cover: the song's artwork, or a tile with a glyph for what has none.
struct NoteCover: View {
    let choice: NoteChoice?
    let size: CGFloat

    var body: some View {
        switch choice {
        case let .library(song)?:
            ArtworkView(template: song.artworkURL, size: size, key: song.effectiveKey)
        case let .catalog(candidate)?:
            ArtworkView(template: candidate.artworkURL, size: size, key: nil)
        case .typed?, nil:
            // A song with no art: the artwork placeholder's star, as every song without a picture shows.
            ArtworkView(template: nil, size: size, key: nil)
        case .idea?:
            tile("lightbulb")
        case .skip?:
            tile("xmark")
        }
    }

    private func tile(_ symbol: String) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.18, style: .continuous).fill(Color.surface2)
            Image(systemName: symbol)
                .font(.system(size: max(9, size * 0.34), weight: .medium))
                .foregroundStyle(.ink2)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - A transition

/// One transition the notes make: from, an arrow (a cross for a mashup), into, and its rating; under it the
/// notes, or why it isn't a transition (an end that isn't a song is kept as an idea). Below accessibility sizes
/// From → Into is one line, each title ending in "…" where it's long (N8). At them it stacks: From with the
/// rating at its line's trailing edge, then → Into under it, each title wrapping whole
/// (docs/design/whole-names.md, N8).
private struct NoteLinkRow: View {
    struct End {
        let title: String
        /// Nil when the end isn't a song.
        let songKey: String?
        let isPending: Bool
    }

    let link: ParsedNotes.Link
    let from: End
    let into: End

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The room the rating keeps at the end of From's line when the row stacks.
    @ScaledMetric(relativeTo: .body) private var ratingRoom: CGFloat = RatingStarMark.listWidth + 8

    private enum Outcome {
        case transition
        case idea
        case sameSong
        case pending
    }

    private var outcome: Outcome {
        if from.isPending || into.isPending { return .pending }
        guard let a = from.songKey, let b = into.songKey else { return .idea }
        return a == b ? .sameSong : .transition
    }

    private var notes: String {
        link.notes.map { note in
            switch note {
            case let .text(text): text
            case let .key(key): String(localized: .pasteNotesNoteKey(key))
            case .mix: String(localized: .pasteNotesNoteMix)
            }
        }.joined(separator: " · ")
    }

    private var caption: LocalizedStringResource? {
        switch outcome {
        case .idea: .pasteNotesLinkIdea
        case .sameSong: .pasteNotesLinkSame
        case .transition, .pending: link.tentative ? .mapStatusIdea : nil
        }
    }

    var body: some View {
        let isKept = outcome == .transition || outcome == .pending
        VStack(alignment: .leading, spacing: 4) {
            if dynamicTypeSize.isAccessibilitySize {
                stacked(isKept: isKept)
            } else {
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Text(verbatim: from.title).lineLimit(1)
                        arrow
                        Text(verbatim: into.title).lineLimit(1)
                    }
                    .font(.body)
                    .foregroundStyle(isKept ? Color.primary : Color.ink2)
                    Spacer(minLength: 8)
                    RatingStarMark(link.rating)
                }
            }
            if let caption {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(.ink2)
            }
            if !notes.isEmpty {
                Text(verbatim: notes)
                    .font(.caption)
                    .foregroundStyle(.ink2)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// → between the titles, or × for a mashup.
    private var arrow: some View {
        Image(systemName: link.kind == .mashup ? "multiply" : "arrow.right")
            .font(.caption.weight(.semibold))
            .foregroundStyle(.ink2)
    }

    /// From, then → Into under it, each title whole; the rating on From's first line, at its trailing edge. The
    /// rating is drawn over the lines, so VoiceOver still reads From, the arrow, Into, then the rating.
    private func stacked(isKept: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            WholeTitle(from.title)
                .padding(.trailing, ratingRoom)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                arrow
                WholeTitle(into.title)
            }
        }
        .foregroundStyle(isKept ? Color.primary : Color.ink2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: Alignment(horizontal: .trailing, vertical: .firstTextBaseline)) {
            RatingStarMark(link.rating)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
        }
    }
}

// MARK: - Search

/// Looks for another song for one line: the library's songs, then Apple Music's. A tap picks one. The search
/// starts as the line's own words. Wherever Apple Music has a song the library has already, it's the
/// library's song that's picked.
struct NoteSearchPage: View {
    let reference: ParsedNotes.Reference?
    let onPick: (NoteChoice) -> Void

    @Environment(AppleMusic.self) private var music
    @Environment(LibraryModel.self) private var library
    @State private var query: String
    @State private var results: [CatalogCandidate] = []
    @State private var phase: Phase = .idle
    @State private var membership: LibraryMembership?
    #if os(macOS)
    @FocusState private var isFieldFocused: Bool
    #endif

    private enum Phase {
        case idle
        case searching
        case done
        case failed
    }

    init(reference: ParsedNotes.Reference?, onPick: @escaping (NoteChoice) -> Void) {
        self.reference = reference
        self.onPick = onPick
        _query = State(initialValue: reference?.query ?? "")
    }

    private var trimmed: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var librarySongs: [Song] {
        trimmed.isEmpty ? [] : Array(GoToSongSearch.results(library.songs, query: trimmed).prefix(6))
    }

    /// The catalog's songs that aren't the library's: those are above.
    private var catalogChoices: [NoteChoice] {
        let membership = membership ?? LibraryMembership(songs: [])
        let inLibrary = Set(librarySongs.map(\.id))
        return results.compactMap { candidate in
            if let song = membership.song(for: candidate) {
                return inLibrary.contains(song.id) ? nil : .library(song)
            }
            return .catalog(candidate)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            #if os(macOS)
            TextField(text: $query, prompt: Text(.pasteNotesSearchPrompt)) { Text(.pasteNotesSearchPrompt) }
                .textFieldStyle(.roundedBorder)
                .controlSize(.large)
                .autocorrectionDisabled()
                .focused($isFieldFocused)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .onAppear { isFieldFocused = true }
            Divider()
            #endif
            list
        }
        .background(Color.nightNavy)
        #if os(iOS)
        .navigationTitle(Text(.pasteNotesSearchTitle))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(.pasteNotesSearchPrompt))
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        #endif
        .task {
            if membership == nil { membership = LibraryMembership(songs: library.songs) }
        }
        .task(id: trimmed) { await search() }
    }

    private var list: some View {
        List {
            let songs = librarySongs
            if !songs.isEmpty {
                Section {
                    ForEach(songs) { song in
                        resultRow(
                            cover: ArtworkView(template: song.artworkURL, size: 44, key: song.effectiveKey),
                            title: song.display.title, artists: song.display.artists
                        ) { onPick(.library(song)) }
                    }
                } header: {
                    header(.sectionLibrary)
                }
            }
            let catalog = catalogChoices
            if !catalog.isEmpty || phase == .failed {
                Section {
                    ForEach(Array(catalog.enumerated()), id: \.offset) { _, choice in
                        switch choice {
                        case let .library(song):
                            resultRow(
                                cover: ArtworkView(template: song.artworkURL, size: 44, key: song.effectiveKey),
                                title: song.display.title, artists: song.display.artists
                            ) { onPick(choice) }
                        case let .catalog(candidate):
                            resultRow(
                                cover: ArtworkView(template: candidate.artworkURL, size: 44, key: nil),
                                title: candidate.title, artists: candidate.artist
                            ) { onPick(choice) }
                        case .typed, .idea, .skip:
                            EmptyView()
                        }
                    }
                    if phase == .failed {
                        Text(.pasteNotesSearchFailed)
                            .font(.subheadline)
                            .foregroundStyle(.ink2)
                            .noteSearchRow()
                    }
                } header: {
                    header(.jotAppleMusic)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .overlay {
            if !trimmed.isEmpty, phase == .done, librarySongs.isEmpty, catalogChoices.isEmpty {
                ContentUnavailableView.search(text: trimmed)
            } else if phase == .searching, librarySongs.isEmpty, catalogChoices.isEmpty {
                ProgressView()
                    .controlSize(.large)
            }
        }
    }

    private func header(_ title: LocalizedStringResource) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.ink2)
            .textCase(nil)
            .accessibilityAddTraits(.isHeader)
            .nightListHeader()
    }

    private func resultRow(cover: some View, title: String, artists: String, pick: @escaping () -> Void) -> some View {
        Button(action: pick) {
            HStack(spacing: 12) {
                cover
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(verbatim: artists)
                        .font(.subheadline)
                        .foregroundStyle(.ink2)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .noteSearchRow()
    }

    /// Waits for a pause in typing, then asks Apple Music.
    private func search() async {
        results = []
        guard trimmed.count >= 2 else {
            phase = .idle
            return
        }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        phase = .searching
        do {
            let found = try await music.search(trimmed, limit: 15)
            guard !Task.isCancelled else { return }
            results = found
            phase = .done
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            phase = .failed
        }
    }
}

private extension View {
    func noteSearchRow() -> some View {
        listRowBackground(Color.clear)
            #if os(iOS)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            #endif
            .listRowSeparatorTint(.hairline)
    }
}
