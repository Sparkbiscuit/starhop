import StarhopCore
import SwiftUI

/// Jot a Transition (docs/plans/sprint-2026-11-17.md, point 1; docs/design/navigation.md, Add): the
/// frictionless capture Starhop exists for. Nick hears Ritual, thinks it'd go into Saving Up, opens the app
/// and saves the pair, the way he'd have typed it into Notes.
///
/// Two fields, From and Into. Each searches the library as you type; a song that isn't there yet can go in
/// as typed ("Add “Ritual - Tiësto”"), and Apple Music's results join when the catalog search is wired.
/// Typing the way his notes are written fills both: "Ritual > Saving Up" moves "Saving Up" to Into the
/// moment the `>` is followed by anything (the web's notes grammar, `NotesParser`, so `→`, `->` and `x`
/// for a mashup work too). With From picked and Into empty, Into opens on the library's best matches for
/// From, with the chips that say why.
///
/// Once both are picked, flames and a note are optional; Save (⌘Return, or Return in the note) saves it
/// and closes, and the window says "Saved" with a way to see it on the Star Map. Text in From with nothing
/// picked can be kept as an idea instead. One undo takes the whole jot back, songs it added included.
struct JotSheet: View {
    let request: AppModel.JotRequest

    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var fromQuery = ""
    @State private var intoQuery = ""
    @State private var from: JotPick?
    @State private var into: JotPick?
    @State private var rating = 0
    @State private var notes = ""
    @State private var isMashup = false
    @State private var highlight = 0
    @State private var didStart = false
    @FocusState private var focus: Field?

    enum Field: Hashable {
        case from
        case into
        case notes
    }

    /// The field whose results show: the focused one, or the first one still empty.
    private var activeSlot: Field? {
        switch focus {
        case .from? where from == nil: .from
        case .into? where into == nil: .into
        case .notes?: nil
        default: from == nil ? .from : (into == nil ? .into : nil)
        }
    }

    private var canSave: Bool {
        guard let from, let into else { return false }
        return !from.isSame(as: into)
    }

    var body: some View {
        let rows = rows(for: activeSlot)
        Group {
            #if os(iOS)
            phone(rows)
            #else
            mac(rows)
            #endif
        }
        .onAppear(perform: start)
        .onAppear { app.isEditingText = true }
        .onDisappear { app.isEditingText = false }
        // The split waits for a pause in typing, so letters typed while focus moves to Into aren't lost.
        .task(id: fromQuery) {
            guard JotText.split(fromQuery) != nil else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            split(fromQuery)
        }
        .onChange(of: activeSlot) { highlight = 0 }
        .onChange(of: fromQuery) { highlight = 0 }
        .onChange(of: intoQuery) { highlight = 0 }
    }

    // MARK: - iPhone and iPad

    #if os(iOS)
    private func phone(_ rows: [JotRow]) -> some View {
        NavigationStack {
            VStack(spacing: 0) {
                fields
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                Divider().overlay(Color.hairline)
                results(rows)
            }
            .background(Color.nightNavy)
            .navigationTitle(Text(.jotTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(action: save) { Text(.jotSave) }
                        .disabled(!canSave)
                        .keyboardShortcut(.return, modifiers: .command)
                        .accessibilityIdentifier("jot.save")
                }
            }
        }
    }
    #endif

    // MARK: - Mac

    #if os(macOS)
    private func mac(_ rows: [JotRow]) -> some View {
        VStack(spacing: 0) {
            Text(.jotTitle)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 10)
                .accessibilityAddTraits(.isHeader)
            fields
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            Divider()
            results(rows)
            Divider()
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(action: save) { Text(.jotSave) }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!canSave)
                    .accessibilityIdentifier("jot.save")
            }
            .buttonStyle(.glass)
            .padding(12)
        }
        .frame(width: 520, height: 600)
        .background(Color.nightNavy)
    }
    #endif

    // MARK: - The two fields

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            slot(.from)
            connector
            slot(.into)
            if from != nil, into != nil {
                details
                    .padding(.top, 14)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            } else if from == nil, fromQuery.isEmpty {
                Text(.jotHint)
                    .font(.footnote)
                    .foregroundStyle(.ink2)
                    .padding(.top, 10)
                    .padding(.leading, Self.labelWidth + 12)
                    .transition(.opacity)
            }
        }
        .animation(Motion.standard, value: from == nil)
        .animation(Motion.standard, value: into == nil)
    }

    private static let labelWidth: CGFloat = 44

    @ViewBuilder
    private func slot(_ field: Field) -> some View {
        let pick = field == .from ? from : into
        HStack(spacing: 12) {
            Text(field == .from ? .jotFrom : .jotInto)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.ink2)
                .frame(width: Self.labelWidth, alignment: .leading)
                .accessibilityHidden(true)
            if let pick {
                JotChip(pick: pick, onClear: { clear(field) })
                    .accessibilityLabel(Text(field == .from ? .jotFrom : .jotInto))
                    .accessibilityValue(Text(verbatim: pick.song.display.title))
            } else {
                TextField(text: field == .from ? $fromQuery : $intoQuery, prompt: Text(.jotPrompt)) {
                    Text(field == .from ? .jotFrom : .jotInto)
                }
                .textFieldStyle(.plain)
                .font(.body)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .submitLabel(.next)
                #endif
                .focused($focus, equals: field)
                .onSubmit {
                    if field == .from, JotText.split(fromQuery) != nil {
                        split(fromQuery)
                    } else {
                        pickHighlighted(in: field)
                    }
                }
                #if os(macOS)
                .onKeyPress(.downArrow) { moveHighlight(1, in: field) }
                .onKeyPress(.upArrow) { moveHighlight(-1, in: field) }
                #endif
                .accessibilityIdentifier(field == .from ? "jot.from" : "jot.into")
                .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, pick == nil ? 0 : 6)
        .background(Color.surface1, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(focus == field ? Color.goldText.opacity(0.6) : Color.hairline)
        }
    }

    /// Between the fields: the hop, as a dotted line down to a star, and Swap.
    private var connector: some View {
        HStack(spacing: 8) {
            Image(systemName: isMashup ? "plus" : "arrow.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.goldText)
                .frame(width: Self.labelWidth, alignment: .center)
                .accessibilityHidden(true)
            if let from, let into, !from.isSame(as: into) {
                // How the pair mixes, in the picker's words (Relative, +6%), right where the hop is.
                RelationChips(from: from.song, to: into.song, proven: false)
                    .transition(.opacity)
            }
            Spacer(minLength: 0)
            Button {
                swap()
            } label: {
                Label { Text(.jotSwap) } icon: { Image(systemName: "arrow.up.arrow.down") }
                    .labelStyle(.iconOnly)
                    .font(.footnote.weight(.semibold))
                    .frame(width: 32, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.ink2)
            .disabled(from == nil && into == nil && fromQuery.isEmpty && intoQuery.isEmpty)
            .help(Text(.jotSwap))
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
    }

    /// Flames, mashup and a note, once both songs are in.
    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                FlameRating(rating: rating) { rating = $0 }
                Spacer(minLength: 0)
                Toggle(isOn: $isMashup) { Text(.jotMashup) }
                    .toggleStyle(.button)
                    .font(.subheadline.weight(.semibold))
                    .tint(.goldText)
                    .accessibilityIdentifier("jot.mashup")
            }
            TextField(text: $notes, prompt: Text(.jotNotePrompt), axis: .vertical) {
                Text(.jotNotePrompt)
            }
            .textFieldStyle(.plain)
            .lineLimit(1...4)
            .focused($focus, equals: .notes)
            .onSubmit(save)
            .padding(12)
            .background(Color.surface1, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.hairline)
            }
            .accessibilityIdentifier("jot.notes")
        }
    }

    // MARK: - Results

    private func results(_ rows: [JotRow]) -> some View {
        ScrollViewReader { proxy in
            List {
                if let header = header(for: activeSlot), !rows.isEmpty {
                    Section {
                        rowList(rows)
                    } header: {
                        Text(header)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.ink2)
                            .textCase(nil)
                    }
                } else {
                    rowList(rows)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.nightNavy)
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: highlight) { _, index in
                if rows.indices.contains(index) { proxy.scrollTo(rows[index].id) }
            }
        }
    }

    private func rowList(_ rows: [JotRow]) -> some View {
        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
            JotRowView(row: row, reference: activeSlot == .into ? from?.song : nil, isHighlighted: isHighlighted(index)) {
                take(row)
            }
            .listRowBackground(isHighlighted(index) ? Color.surface3 : Color.clear)
            #if os(iOS)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            #endif
            .listRowSeparatorTint(.hairline)
        }
    }

    private func isHighlighted(_ index: Int) -> Bool {
        #if os(macOS)
        highlight == index
        #else
        false
        #endif
    }

    private func header(for slot: Field?) -> LocalizedStringResource? {
        guard let slot else { return nil }
        let query = (slot == .from ? fromQuery : intoQuery).trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty, slot == .into, from != nil { return .pickerSectionBest }
        if query.isEmpty { return .jotRecent }
        return nil
    }

    /// What the active field offers: the library's matches, then the song as typed, then (in From, with
    /// nothing to pair it with yet) keeping the text as an idea. Empty, From shows the newest songs and Into
    /// the best matches for From.
    private func rows(for slot: Field?) -> [JotRow] {
        guard let slot else { return [] }
        let other = slot == .from ? into : from
        let query = (slot == .from ? fromQuery : intoQuery).trimmingCharacters(in: .whitespacesAndNewlines)
        // A line that links two songs is about to split; it isn't a song to search for.
        if slot == .from, JotText.split(query) != nil { return [] }
        if query.isEmpty {
            if slot == .into, let base = from?.song, !(from?.isNew ?? true) {
                let ranked = NextSongRanking.ranked(library.songs, relativeTo: base, direction: .next)
                return ranked.prefix(12).map { JotRow.song($0) }
            }
            let recent = library.songs.sorted { $0.addedAt > $1.addedAt }
            return recent.filter { $0.id != other?.song.id }.prefix(12).map { JotRow.song($0) }
        }
        var rows = GoToSongSearch.results(library.songs, query: query)
            .filter { $0.id != other?.song.id }
            .prefix(8)
            .map { JotRow.song($0) }
        let typed = JotText.song(from: query)
        let exact = rows.contains { row in
            guard case let .song(song) = row else { return false }
            return TextNormalizer.normalize(song.title) == TextNormalizer.normalize(typed.title)
        }
        if !exact { rows.append(.typed(title: typed.title, artist: typed.artist)) }
        if slot == .from, into == nil, intoQuery.isEmpty { rows.append(.idea(query)) }
        return rows
    }

    // MARK: - Picking

    private func take(_ row: JotRow) {
        guard let slot = activeSlot else { return }
        switch row {
        case let .song(song):
            fill(slot, with: JotPick(song: song, isNew: false))
        case let .typed(title, artist):
            let song = Song(
                id: SongID.local(), title: title, artist: artist,
                origin: SongOrigin(kind: .manual, raw: slot == .from ? fromQuery : intoQuery)
            )
            fill(slot, with: JotPick(song: song, isNew: true))
        case let .idea(text):
            if actions.newIdea(text: text) != nil {
                app.noteJotSaved(.idea(text))
                dismiss()
            }
        }
    }

    private func fill(_ slot: Field, with pick: JotPick) {
        Haptics.selection()
        withAnimation(Motion.standard.current) {
            if slot == .from {
                from = pick
                fromQuery = ""
            } else {
                into = pick
                intoQuery = ""
            }
        }
        focus = from == nil ? .from : (into == nil ? .into : .notes)
    }

    private func clear(_ slot: Field) {
        withAnimation(Motion.standard.current) {
            if slot == .from { from = nil } else { into = nil }
        }
        focus = slot
    }

    private func swap() {
        withAnimation(Motion.standard.current) {
            (from, into) = (into, from)
            (fromQuery, intoQuery) = (intoQuery, fromQuery)
        }
    }

    private func pickHighlighted(in slot: Field) {
        let rows = rows(for: slot)
        guard !rows.isEmpty else { return }
        let index = rows.indices.contains(highlight) ? highlight : 0
        // Return never keeps a bare word as an idea by accident: it takes a song, or the song as typed.
        if case .idea = rows[index], let firstSong = rows.firstIndex(where: { if case .idea = $0 { false } else { true } }) {
            take(rows[firstSong])
        } else {
            take(rows[index])
        }
    }

    #if os(macOS)
    private func moveHighlight(_ step: Int, in slot: Field) -> KeyPress.Result {
        let count = rows(for: slot).count
        guard count > 0 else { return .ignored }
        highlight = min(max(highlight + step, 0), count - 1)
        return .handled
    }
    #endif

    /// Notes grammar in From: "Ritual > Saving Up" moves "Saving Up" to Into (and a mashup's `x` turns
    /// Mashup on), as soon as there's text after the separator.
    private func split(_ text: String) {
        guard from == nil, into == nil else { return }
        guard let parts = JotText.split(text) else { return }
        isMashup = parts.isMashup
        if parts.rating > 0 { rating = parts.rating }
        fromQuery = parts.from
        intoQuery = parts.into
        if let song = autoPick(parts.from) {
            from = JotPick(song: song, isNew: false)
            fromQuery = ""
        }
        focus = .into
    }

    /// A song the text names without doubt: the only match, or one whose title is exactly the text.
    private func autoPick(_ text: String) -> Song? {
        let matches = GoToSongSearch.results(library.songs, query: text)
        if matches.count == 1 { return matches[0] }
        let typed = TextNormalizer.normalize(JotText.song(from: text).title)
        let exact = matches.filter { TextNormalizer.normalize($0.title) == typed }
        return exact.count == 1 ? exact[0] : nil
    }

    private func start() {
        guard !didStart else { return }
        didStart = true
        if let id = request.fromSongID, let song = library.song(id) {
            from = JotPick(song: song, isNew: false)
            focus = .into
        } else {
            focus = .from
        }
        if let text = request.text, from == nil {
            fromQuery = text
        }
    }

    // MARK: - Saving

    private func save() {
        guard canSave, let from, let into else { return }
        let saved = actions.jot(
            from: from.end, to: into.end, kind: isMashup ? .mashup : .transition, rating: rating, notes: notes
        )
        guard let saved else { return }
        app.noteJotSaved(.transition(id: saved.id, fromID: saved.from, title: from.song.display.title, into: into.song.display.title))
        dismiss()
    }
}

// MARK: - Picks and rows

/// A song chosen for one end of a jot: from the library, or new (typed, or found on Apple Music).
struct JotPick: Hashable {
    let song: Song
    let isNew: Bool

    var end: LibraryActions.JotEnd {
        isNew ? .new(song) : .library(song.id)
    }

    /// Two picks are the same song when they're the same library song, or new songs with the same title and
    /// artist (the second would land on the first).
    func isSame(as other: JotPick) -> Bool {
        if song.id == other.song.id { return true }
        guard isNew || other.isNew else { return false }
        return TextNormalizer.normalize(song.title) == TextNormalizer.normalize(other.song.title)
            && TextNormalizer.normalize(song.artist) == TextNormalizer.normalize(other.song.artist)
    }
}

enum JotRow: Identifiable, Hashable {
    case song(Song)
    case typed(title: String, artist: String)
    case idea(String)

    var id: String {
        switch self {
        case let .song(song): "song." + song.id
        case let .typed(title, artist): "typed." + title + "." + artist
        case let .idea(text): "idea." + text
        }
    }
}

/// The text side of Jot: a song typed as "Title - Artist", and a line in the notes grammar.
enum JotText {
    /// "Ritual - Tiësto" is Ritual by Tiësto, as the notes parser reads a line ("Title - Artist"); text with
    /// no dash is all title.
    static func song(from text: String) -> (title: String, artist: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let ref = NotesParser.parse(trimmed).refs.first
        if let title = ref?.titleHint, !title.isEmpty, let artist = ref?.artistHint, !artist.isEmpty {
            return (title, artist)
        }
        return (trimmed, "")
    }

    struct Split: Hashable {
        let from: String
        let into: String
        let isMashup: Bool
        let rating: Int
    }

    /// One line that links two songs ("Ritual > Saving Up", "A → B 🔥🔥", "A x B"), split into its two
    /// songs' text; nil when it doesn't link two yet.
    static func split(_ text: String) -> Split? {
        let parsed = NotesParser.parse(text)
        guard let link = parsed.links.first, let from = parsed.ref(link.from), let into = parsed.ref(link.to) else {
            return nil
        }
        return Split(from: from.raw, into: into.raw, isMashup: link.kind == .mashup, rating: link.rating)
    }
}

/// A picked song in its field: art, title and artist, the key, and a clear button.
private struct JotChip: View {
    let pick: JotPick
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ArtworkView(template: pick.song.artworkURL, size: 36, key: pick.song.effectiveKey, cornerRadius: 6)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: pick.song.display.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Group {
                    if pick.isNew {
                        Text(pick.song.artist.isEmpty ? .jotNewSongBadge : .jotNewSongBy(pick.song.display.artists))
                    } else {
                        Text(verbatim: pick.song.display.artists)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            if !pick.isNew {
                KeyBadge(pick.song.effectiveKey, size: .small)
            }
            Button(action: onClear) {
                Image(systemName: "xmark.circle.fill")
                    .font(.body)
                    .foregroundStyle(.ink3)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(.jotClear))
        }
    }
}

private struct JotRowView: View {
    let row: JotRow
    /// From, when this is Into's list: the chips say how each song mixes after it.
    let reference: Song?
    let isHighlighted: Bool
    let onPick: () -> Void

    var body: some View {
        Button(action: onPick) {
            HStack(spacing: 12) {
                leading
                VStack(alignment: .leading, spacing: 2) {
                    title
                    subtitle
                }
                Spacer(minLength: 0)
                trailing
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
            .foregroundStyle(Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .accessibilityIdentifier("jot.row.\(row.id)")
    }

    @ViewBuilder
    private var leading: some View {
        switch row {
        case let .song(song):
            ArtworkView(template: song.artworkURL, size: 40, key: song.effectiveKey, cornerRadius: 6)
        case .typed:
            glyph("plus")
        case .idea:
            glyph("lightbulb")
        }
    }

    private func glyph(_ name: String) -> some View {
        Image(systemName: name)
            .font(.body.weight(.semibold))
            .foregroundStyle(.goldText)
            .frame(width: 40, height: 40)
            .background(Color.surface2, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var title: some View {
        switch row {
        case let .song(song):
            Text(verbatim: song.display.title).font(.body).lineLimit(1)
        case let .typed(title, _):
            Text(.jotAddTyped(title)).font(.body).lineLimit(1)
        case let .idea(text):
            Text(.jotKeepAsIdea(text)).font(.body).lineLimit(1)
        }
    }

    @ViewBuilder
    private var subtitle: some View {
        switch row {
        case let .song(song):
            if let reference {
                HStack(spacing: 6) {
                    Text(verbatim: song.display.artists).lineLimit(1)
                    RelationChips(from: reference, to: song, proven: false)
                }
                .font(.subheadline)
                .foregroundStyle(.ink2)
            } else {
                Text(verbatim: song.display.artists)
                    .font(.subheadline)
                    .foregroundStyle(.ink2)
                    .lineLimit(1)
            }
        case let .typed(_, artist):
            Text(artist.isEmpty ? .jotTypedSubtitle : .jotTypedSubtitleBy(artist))
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(1)
        case .idea:
            Text(.jotIdeaSubtitle)
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(1)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if case let .song(song) = row {
            HStack(spacing: 8) {
                KeyBadge(song.effectiveKey, size: .small)
                BPMText(song.effectiveBPM)
            }
        }
    }
}
