import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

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
    @Environment(AppleMusic.self) private var appleMusic
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    @State private var fromQuery = ""
    @State private var intoQuery = ""
    @State private var from: JotPick?
    @State private var into: JotPick?
    @State private var rating = 0
    @State private var notes = ""
    @State private var isMashup = false
    /// The key Into is played in for this hop, when not its own ("Wasted in Gflat").
    @State private var toKey: MusicalKey?
    @State private var highlight = 0
    @State private var didStart = false
    /// Apple Music's songs for the active field's text, and the text they're for.
    @State private var catalog: (query: String, results: [CatalogCandidate]) = ("", [])
    /// What Apple Music is playing as the sheet opens, offered first in From (iPhone and iPad).
    @State private var playing: JotPick?
    /// The notes matcher over the library, for text that mixes title and artist ("wasted tiesto"), which
    /// Go to Song's search, matching one field at a time, misses. Rebuilt when the library changes.
    @State private var matcher = NoteMatching(librarySongs: [])
    /// Saved: Save shows a checkmark and the sheet leaves half a second later (no toast; art-bar rule 13).
    @State private var isSaved = false
    /// The ">" hint shows until the first jot is saved.
    @AppStorage("jotHintRetired") private var hintRetired = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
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
        .onChange(of: library.revision, initial: true) {
            matcher = NoteMatching(librarySongs: library.songs)
        }
        .onAppear(perform: start)
        #if os(iOS)
        .task { await findNowPlaying() }
        #endif
        .onAppear { app.isEditingText = true }
        .onDisappear { app.isEditingText = false }
        // The split waits for a pause in typing, so letters typed while focus moves to Into aren't lost.
        .task(id: fromQuery) {
            guard JotText.split(fromQuery) != nil else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            split(fromQuery)
        }
        // Apple Music, a beat after typing stops, under the library's matches.
        .task(id: catalogKey) { await searchCatalog() }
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
                    Button(action: save) { saveLabel }
                        .disabled(!canSave || isSaved)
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
                Button(action: save) { saveLabel }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!canSave || isSaved)
                    .accessibilityIdentifier("jot.save")
            }
            .buttonStyle(.glass)
            .padding(12)
        }
        .frame(width: 520, height: 600)
        .background(Color.nightNavy)
    }
    #endif

    /// "Save", and a checkmark once it has (the symbol replacing the word).
    @ViewBuilder
    private var saveLabel: some View {
        if isSaved {
            Image(systemName: "checkmark")
                .fontWeight(.semibold)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(Text(.jotSaved))
        } else {
            Text(.jotSave)
        }
    }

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
            } else if from == nil, fromQuery.isEmpty, !hintRetired {
                Text(.jotHint)
                    .font(.footnote)
                    .foregroundStyle(.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .padding(.leading, artCentre - 8)
                    .transition(.opacity)
            }
        }
        .animation(Motion.standard, value: from == nil)
        .animation(Motion.standard, value: into == nil)
    }

    /// The From and Into column, growing with the text so the words never clip.
    @ScaledMetric(relativeTo: .subheadline) private var labelWidth: CGFloat = 44
    /// Each field's row is at least 56pt, empty or filled, so Into never moves when From fills (art-bar
    /// rule 4); larger text makes it taller.
    private static let rowHeight: CGFloat = 56
    /// The art column's centre, from the field's leading edge: padding, the label, the gap, half the art.
    private var artCentre: CGFloat { 12 + labelWidth + 12 + 20 }

    @ViewBuilder
    private func slot(_ field: Field) -> some View {
        let pick = field == .from ? from : into
        HStack(spacing: 12) {
            Text(field == .from ? .jotFrom : .jotInto)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.ink2)
                .frame(width: labelWidth, alignment: .leading)
                .accessibilityHidden(true)
            if let pick {
                JotChip(pick: pick, label: field == .from ? .jotFrom : .jotInto, onClear: { clear(field) })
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
        .frame(minHeight: Self.rowHeight)
        .background(Color.surface1, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(focus == field ? Color.goldText.opacity(0.6) : Color.hairline)
        }
    }

    /// Between the fields, the hop drawn the map's way (docs/design/desk/2026-11-17-jot.md, note 2): a 2pt
    /// line in the art column from From's art to Into's, dashed `ink3` until both songs are in, then the two
    /// keys' colours with the arrival dot. The pair's chips sit 12pt to its right; Swap stays trailing.
    private var connector: some View {
        let both = from != nil && into != nil
        return HStack(spacing: 0) {
                if let from, let into, !from.isSame(as: into) {
                    // How the pair mixes, in the picker's words (Relative, +6%), right where the hop is.
                    RelationChips(from: from.song, to: into.song, proven: false, wraps: true, toKey: toKey)
                        .padding(.leading, artCentre + 12)
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
                Button {
                    swap()
                } label: {
                    Label { Text(.jotSwap) } icon: { Image(systemName: "arrow.up.arrow.down") }
                        .labelStyle(.iconOnly)
                        .font(.footnote.weight(.semibold))
                        .frame(width: 44, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.ink2)
                .disabled(from == nil && into == nil && fromQuery.isEmpty && intoQuery.isEmpty)
                .help(Text(.jotSwap))
        }
        .frame(minHeight: 28)
        .background(alignment: .leading) {
            JotHopLine(
                fromColor: keyColor(from?.song), intoColor: toKey.map { KeyPalette.color($0, scheme: colorScheme) } ?? keyColor(into?.song), isDrawn: both,
                reduceMotion: reduceMotion
            )
            .frame(width: 8)
            .padding(.leading, artCentre - 4)
            .accessibilityHidden(true)
        }
        .animation(Motion.standard, value: both)
    }

    private func keyColor(_ song: Song?) -> Color {
        guard let key = song?.effectiveKey else { return .ink3 }
        return KeyPalette.color(key, scheme: colorScheme)
    }

    /// Into's key for this hop, and Mashup.
    @ViewBuilder
    private var pairOptions: some View {
        if let into {
            JotKeyMenu(song: into.song, key: $toKey)
        }
        Toggle(isOn: $isMashup) {
            Label { Text(.jotMashup) } icon: { Image(systemName: "square.on.square") }
        }
        .toggleStyle(JotCapsuleToggleStyle())
        .accessibilityIdentifier("jot.mashup")
    }

    /// What the mix check says about the pair as it would be played (Into's key for this hop counts as the
    /// key shift), for the line under the hop. Nil once the pair is saved (proven), and when neither song's
    /// tempo nor key is known.
    private var mixCheck: (result: MixCheckResult, from: Song, into: Song)? {
        guard let from, let into, !from.isSame(as: into) else { return nil }
        var context = library.mixContext
        context.toKey = toKey == into.song.effectiveKey ? nil : toKey
        let result = MixCheck.check(from: from.song, to: into.song, context: context)
        guard result.band != .proven, result.band != .unknown else { return nil }
        return (result, from.song, into.song)
    }

    /// Flames, mashup and a note, once both songs are in, under the mix check's line.
    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let mixCheck {
                // Three lines: the sheet has room, and the clause that names the fix comes last.
                MixCheckSummary(result: mixCheck.result, from: mixCheck.from, to: mixCheck.into, lines: 3)
                    .padding(.horizontal, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("jot.mixCheck")
            }
            // Flames, then Into's key and Mashup: on one line where they fit (iPad, the Mac), under the
            // flames on a phone, so nothing pushes the sheet past the screen.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    FlameRating(rating: rating) { rating = $0 }
                    Spacer(minLength: 0)
                    pairOptions
                }
                VStack(alignment: .leading, spacing: 10) {
                    FlameRating(rating: rating) { rating = $0 }
                    HStack(spacing: 10) {
                        pairOptions
                        Spacer(minLength: 0)
                    }
                }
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
            if slot == .from, let playing, playing.song.id != into?.song.id {
                let recent = library.songs.sorted { $0.addedAt > $1.addedAt }
                    .filter { $0.id != playing.song.id && $0.id != other?.song.id }
                return [.playing(playing)] + recent.prefix(11).map { JotRow.song($0) }
            }
            if slot == .into, let base = from?.song, !(from?.isNew ?? true) {
                let ranked = NextSongRanking.ranked(library.songs, relativeTo: base, direction: .next)
                return ranked.prefix(12).map { JotRow.song($0) }
            }
            let recent = library.songs.sorted { $0.addedAt > $1.addedAt }
            return recent.filter { $0.id != other?.song.id }.prefix(12).map { JotRow.song($0) }
        }
        // The notes matcher's sure match and near ones first ("wasted tiesto" is Wasted by Tiësto), then Go to
        // Song's results by title and artist.
        let noted = libraryMatches(query)
        let searched = GoToSongSearch.results(library.songs, query: query)
        var seen: Set<String> = []
        var rows = (noted + searched)
            .filter { $0.id != other?.song.id && seen.insert($0.id).inserted }
            .prefix(8)
            .map { JotRow.song($0) }
        let typed = JotText.song(from: query)
        let exact = rows.contains { row in
            guard case let .song(song) = row else { return false }
            return TextNormalizer.normalize(song.title) == TextNormalizer.normalize(typed.title)
        }
        if catalog.query == query {
            // Songs he already has show once, from the library, above.
            let inLibrary = Set(library.songs.compactMap(\.appleMusicId))
            let taken = other?.song.appleMusicId
            rows += catalog.results
                .filter { !inLibrary.contains($0.appleMusicId) && $0.appleMusicId != taken }
                .prefix(6)
                .map { JotRow.catalog($0) }
        }
        if !exact { rows.append(.typed(title: typed.title, artist: typed.artist)) }
        if slot == .from, into == nil, intoQuery.isEmpty { rows.append(.idea(query)) }
        return rows
    }

    // MARK: - Apple Music

    #if os(iOS)
    /// Apple Music's now playing, as the library's song when he has it.
    private func findNowPlaying() async {
        guard let candidate = await appleMusic.nowPlaying() else { return }
        if let have = library.songs.first(where: { $0.appleMusicId == candidate.appleMusicId }) {
            playing = JotPick(song: have, source: .library)
        } else {
            playing = JotPick(song: Song(candidate: candidate, origin: SongOrigin(kind: .search)), source: .appleMusic)
        }
    }
    #endif

    private var activeQuery: String {
        guard let slot = activeSlot else { return "" }
        return (slot == .from ? fromQuery : intoQuery).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var catalogKey: String {
        "\(activeSlot == .into ? "into" : "from")|\(activeQuery)"
    }

    private func searchCatalog() async {
        let query = activeQuery
        guard query.count >= 2, activeSlot != nil, !(activeSlot == .from && JotText.split(query) != nil) else {
            if !catalog.results.isEmpty { catalog = ("", []) }
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        let results = (try? await appleMusic.search(query, limit: 12)) ?? []
        guard !Task.isCancelled else { return }
        // The web's matcher orders them, so "peggy gou nanana" puts Nanana first, not the search's top hit.
        catalog = (query, CatalogMatcher.rank(query, results).map(\.candidate))
    }

    // MARK: - Picking

    private func take(_ row: JotRow) {
        guard let slot = activeSlot else { return }
        switch row {
        case let .song(song):
            fill(slot, with: JotPick(song: song, source: .library))
        case let .catalog(candidate):
            let song = Song(candidate: candidate, origin: SongOrigin(kind: .search, raw: activeQuery))
            fill(slot, with: JotPick(song: song, source: .appleMusic))
        case let .playing(pick):
            fill(slot, with: pick)
        case let .typed(title, artist):
            let song = Song(
                id: SongID.local(), title: title, artist: artist,
                origin: SongOrigin(kind: .manual, raw: slot == .from ? fromQuery : intoQuery)
            )
            fill(slot, with: JotPick(song: song, source: .typed))
        case let .idea(text):
            if actions.newIdea(text: text) != nil {
                confirmAndLeave()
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
        if let key = parts.toKey { toKey = key }
        fromQuery = parts.from
        intoQuery = parts.into
        if let song = autoPick(parts.from) {
            from = JotPick(song: song, source: .library)
            fromQuery = ""
        }
        // A whole line from his notes can fill both: Into too, when the library is sure of it.
        if parts.into.count > 2, let song = autoPick(parts.into), song.id != from?.song.id {
            into = JotPick(song: song, source: .library)
            intoQuery = ""
        }
        focus = from == nil ? .from : (into == nil ? .into : nil)
    }

    /// The library songs the notes matcher finds for text: its sure match, then its near ones.
    private func libraryMatches(_ text: String) -> [Song] {
        guard let ref = NotesParser.parse(text).refs.first else { return [] }
        let match = matcher.libraryMatch(for: ref)
        return (match.song.map { [$0] } ?? []) + match.candidates
    }

    /// A song the text names without doubt: the notes matcher's sure match, the only search result, or one
    /// whose title is exactly the text.
    private func autoPick(_ text: String) -> Song? {
        if let ref = NotesParser.parse(text).refs.first, let sure = matcher.libraryMatch(for: ref).song { return sure }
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
            from = JotPick(song: song, source: .library)
            if let toID = request.toSongID, toID != id, let next = library.song(toID) {
                // Try Next: both songs are in, so the flames and the note are next.
                into = JotPick(song: next, source: .library)
                focus = nil
            } else {
                focus = .into
            }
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
            from: from.end, to: into.end, kind: isMashup ? .mashup : .transition, rating: rating, notes: notes,
            toKey: toKey == into.song.effectiveKey ? nil : toKey
        )
        guard saved != nil else { return }
        confirmAndLeave()
    }

    /// Save's checkmark and a success tap, then the sheet goes half a second later (with Reduce Motion, the
    /// same without the symbol's animation).
    private func confirmAndLeave() {
        hintRetired = true
        withAnimation(reduceMotion ? nil : Motion.standard.current) { isSaved = true }
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            dismiss()
        }
    }
}

// MARK: - Picks and rows

/// A song chosen for one end of a jot: from the library, or new (typed, or found on Apple Music).
struct JotPick: Hashable {
    enum Source: Hashable {
        case library
        case appleMusic
        case typed
    }

    let song: Song
    let source: Source

    var isNew: Bool {
        source != .library
    }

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
    case catalog(CatalogCandidate)
    /// What Apple Music is playing now.
    case playing(JotPick)
    case typed(title: String, artist: String)
    case idea(String)

    var id: String {
        switch self {
        case let .song(song): "song." + song.id
        case let .catalog(candidate): "am." + candidate.appleMusicId
        case let .playing(pick): "playing." + pick.song.id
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
        /// "in Gflat": the key Into is played in.
        let toKey: MusicalKey?
    }

    /// One line that links two songs ("Ritual > Saving Up", "A → B 🔥🔥", "A x B"), split into its two
    /// songs' text; nil when it doesn't link two yet.
    static func split(_ text: String) -> Split? {
        let parsed = NotesParser.parse(text)
        guard let link = parsed.links.first, let from = parsed.ref(link.from), let into = parsed.ref(link.to) else {
            return nil
        }
        // The second song's text without its "in Gflat": the key is kept apart, not searched for.
        let intoText = into.query.isEmpty ? into.raw : into.query
        return Split(
            from: from.raw, into: link.playedKey == nil ? into.raw : intoText, isMashup: link.kind == .mashup,
            rating: link.rating, toKey: link.playedKey
        )
    }
}

/// A picked song in its field: art, title and artist, the key, and a clear button.
private struct JotChip: View {
    let pick: JotPick
    /// "From" or "Into", for VoiceOver: the song reads as "From, Wasted", and Clear stays its own button.
    let label: LocalizedStringResource
    let onClear: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            ArtworkView(template: pick.song.artworkURL, size: 40, key: pick.song.effectiveKey, cornerRadius: 6)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: pick.song.display.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Group {
                    if pick.source == .typed {
                        Text(pick.song.artist.isEmpty ? .jotNewSongBadge : .jotNewSongBy(pick.song.display.artists))
                    } else {
                        Text(verbatim: pick.song.display.artists)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(label))
            .accessibilityValue(Text(verbatim: pick.song.display.title + ", " + pick.song.display.artists))
            Spacer(minLength: 0)
            if !pick.isNew {
                KeyBadge(pick.song.effectiveKey, size: .small, songID: pick.song.id)
                    .accessibilityHidden(true)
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
        case let .catalog(candidate):
            ArtworkView(template: candidate.artworkURL, size: 40, key: nil, cornerRadius: 6)
        case let .playing(pick):
            ArtworkView(template: pick.song.artworkURL, size: 40, key: pick.song.effectiveKey, cornerRadius: 6)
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
        case let .catalog(candidate):
            Text(verbatim: candidate.title).font(.body).lineLimit(1)
        case let .playing(pick):
            Text(verbatim: pick.song.display.title).font(.body.weight(.semibold)).lineLimit(1)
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
        case let .catalog(candidate):
            Text(verbatim: candidate.artist)
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(1)
        case let .playing(pick):
            Label {
                Text(.jotNowPlaying(pick.song.display.artists))
            } icon: {
                Image(systemName: "waveform")
                    .symbolEffect(.variableColor.iterative, options: .repeating)
            }
            .font(.subheadline)
            .foregroundStyle(.goldText)
            .lineLimit(1)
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
        switch row {
        case let .song(song):
            SongRowFacts(song: song)
        case .catalog:
            Text(.jotAppleMusic)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.ink3)
        case let .playing(pick):
            KeyBadge(pick.song.effectiveKey, size: .small, songID: pick.song.id)
        case .typed, .idea:
            EmptyView()
        }
    }
}

/// The connector's line (`JotSheet.connector`): dashed `ink3` until both songs are in, then a gradient from
/// From's key colour to Into's that draws on downwards, ending in the tree's 2.5pt arrival dot.
private struct JotHopLine: View {
    let fromColor: Color
    let intoColor: Color
    let isDrawn: Bool
    let reduceMotion: Bool

    @State private var progress: CGFloat = 0

    var body: some View {
        Canvas { context, size in
            let x = size.width / 2
            var line = Path()
            line.move(to: CGPoint(x: x, y: 0))
            line.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(line, with: .color(.ink3), style: StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 3]))
            guard progress > 0 else { return }
            var drawn = Path()
            drawn.move(to: CGPoint(x: x, y: 0))
            drawn.addLine(to: CGPoint(x: x, y: size.height * progress))
            let gradient = Gradient(colors: [fromColor, intoColor])
            context.stroke(
                drawn,
                with: .linearGradient(gradient, startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)),
                style: StrokeStyle(lineWidth: 2, lineCap: .round)
            )
            if progress >= 1 {
                let dot = CGRect(x: x - 2.5, y: size.height - 5, width: 5, height: 5)
                context.fill(Path(ellipseIn: dot), with: .color(intoColor))
            }
        }
        .onChange(of: isDrawn, initial: true) { _, drawn in
            if reduceMotion || !drawn {
                progress = drawn ? 1 : 0
            } else {
                withAnimation(Motion.drawOn.animation(reduceMotion: false)) { progress = 1 }
            }
        }
    }
}

/// Mashup's capsule toggle (desk note 3): 32pt tall; off is `surface2` with `ink2`, on is `surface3` with a
/// 45% `starGold` stroke, the glyph in `goldText`.
private struct JotCapsuleToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
                .font(.subheadline.weight(.semibold))
                .labelStyle(JotCapsuleLabelStyle(isOn: configuration.isOn))
                .padding(.horizontal, 12)
                .frame(height: 32)
                .background(configuration.isOn ? Color.surface3 : Color.surface2, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(Color.starGold.opacity(configuration.isOn ? 0.45 : 0), lineWidth: 1)
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

private struct JotCapsuleLabelStyle: LabelStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon
                .foregroundStyle(isOn ? Color.goldText : Color.ink2)
            configuration.title
                .foregroundStyle(isOn ? Color.primary : Color.ink2)
        }
    }
}

/// Into's key for this hop, as a capsule beside Mashup: its own key until another is picked ("in Gflat"
/// picks one too). The same 24 keys as the transition editor's.
private struct JotKeyMenu: View {
    let song: Song
    @Binding var key: MusicalKey?

    private var played: MusicalKey? { key ?? song.effectiveKey }
    private var isShifted: Bool { key != nil && key != song.effectiveKey }

    var body: some View {
        Menu {
            Button { key = nil } label: { Text(.transitionKeyOwn(song.effectiveKey.map(KeyName.code) ?? String(localized: .transitionFactUnknown))) }
            Divider()
            ForEach(CamelotKey.all, id: \.self) { camelot in
                let musical = Camelot.fromCamelot(camelot)
                Button { key = musical == song.effectiveKey ? nil : musical } label: {
                    Text(verbatim: camelot.code + "  " + KeyName.long(musical))
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "tuningfork")
                    .foregroundStyle(isShifted ? Color.goldText : Color.ink2)
                // No key yet: the fork alone, never a "?" (docs/design/usability-1.md, 2).
                if let played {
                    Text(verbatim: KeyName.code(played))
                        .font(.subheadline.monospaced().weight(.semibold))
                        .foregroundStyle(isShifted ? Color.primary : Color.ink2)
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(isShifted ? Color.surface3 : Color.surface2, in: Capsule())
            .overlay {
                Capsule().strokeBorder(Color.starGold.opacity(isShifted ? 0.45 : 0), lineWidth: 1)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(.jotKeyLabel))
        .accessibilityValue(Text(verbatim: played.map(KeyName.long) ?? ""))
        .accessibilityIdentifier("jot.key")
    }
}
