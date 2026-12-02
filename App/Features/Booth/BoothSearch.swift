import StarhopCore
import SwiftUI

/// Booth's search (docs/design/booth.md, Request and The empty state): a 28pt field, focused, that searches
/// the library first and Apple Music when the library has nothing for it. Rows are 64pt with a 22pt title.
/// Picking an Apple Music song adds it to the library first, so Booth only ever routes between library
/// songs. Request shows it as a sheet; with no song on, it sits in the middle of Booth.
struct BoothSearch: View {
    let metrics: BoothMetrics
    /// A quiet line under the empty field that says what picking does. Request's sheet opened on a bare
    /// field and nothing else (first-use walk 2026-11-24).
    var hint: LocalizedStringResource? = nil
    /// The kind of music on Now, when a song is: it breaks ties between matches that are about as good
    /// (`BoothRequestRank`), in the library's and in Apple Music's. Empty on the empty state.
    var context = IntoContext(families: [])
    /// The library song picked.
    let onPick: (String) -> Void
    /// Recent Nights under the field while nothing is typed: the empty state's, not Request's.
    var showsRecentNights = false

    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(AppleMusic.self) private var appleMusic
    /// The window's model on iPhone and iPad; the Mac's Booth window has none (its menu keys are off there).
    @Environment(AppModel.self) private var app: AppModel?
    @State private var query = ""
    @State private var catalog: (query: String, results: [CatalogCandidate]) = ("", [])
    @FocusState private var isFocused: Bool

    private var trimmed: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var results: [Song] {
        guard !trimmed.isEmpty else { return [] }
        let found = MapText.search(library.songs, query: trimmed)
        if context.isEmpty { return Array(found.prefix(40)) }
        // Genre reorders inside a tier of the first 120, so a house song just past 40 can still come up.
        return Array(BoothRequestRank.rerank(Array(found.prefix(120)), query: trimmed, context: context).prefix(40))
    }

    private var fieldSize: CGFloat { (28 * metrics.scale).rounded() }

    var body: some View {
        let results = results
        VStack(spacing: 12) {
            field
            if let hint, trimmed.isEmpty {
                Text(hint)
                    .font(.booth((17 * metrics.scale).rounded()))
                    .foregroundStyle(Color.boothInk2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, 4)
            }
            ScrollView {
                LazyVStack(spacing: 8) {
                    if showsRecentNights, trimmed.isEmpty {
                        BoothRecentNights(metrics: metrics)
                    }
                    ForEach(results) { song in
                        row(title: song.display.title, artists: song.display.artists, key: song.effectiveKey,
                            bpm: song.effectiveBPM, art: song.artworkURL) { onPick(song.id) }
                    }
                    if results.isEmpty, catalog.query == trimmed, !catalog.results.isEmpty {
                        HStack {
                            BoothLabel(.jotAppleMusic, metrics)
                            Spacer()
                        }
                        .padding(.top, 8)
                        ForEach(catalog.results, id: \.self) { candidate in
                            row(title: candidate.title, artists: candidate.artist, key: nil, bpm: nil, art: candidate.artworkURL) {
                                add(candidate)
                            }
                        }
                    }
                }
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .task(id: results.isEmpty ? trimmed : "") {
            await searchCatalog(trimmed, libraryHasResults: !results.isEmpty)
        }
        .onAppear { isFocused = true }
        // Typing here is typing: N, the digits and Delete aren't the menu's shortcuts while the field has
        // focus, as in every other field (`AppModel.isEditingText`).
        .onChange(of: isFocused) { _, focused in
            app?.isEditingText = focused
        }
        .onDisappear { app?.isEditingText = false }
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.booth(fieldSize * 0.8, weight: .semibold))
                .foregroundStyle(Color.boothInk2)
                .accessibilityHidden(true)
            TextField(text: $query, prompt: Text(.librarySearchPrompt).foregroundStyle(Color.ink3)) {
                Text(.librarySearchPrompt)
            }
            .font(.booth(fieldSize))
            .foregroundStyle(Color.boothInk)
            .focused($isFocused)
            .autocorrectionDisabled()
            #if os(iOS)
            .textInputAutocapitalization(.never)
            #endif
            .submitLabel(.search)
            .onSubmit {
                if let first = results.first { onPick(first.id) }
            }
            // The field's label doesn't reach VoiceOver or Voice Control on iOS (the 1.1 walk): said again here.
            .accessibilityLabel(Text(.librarySearchPrompt))
            .accessibilityIdentifier("booth.search")
        }
        .frame(minHeight: max(64, fieldSize * 2.2))
    }

    /// A result: a library song led by its star, as Booth's options are; an Apple Music one by its cover,
    /// since it has no key yet. Type on black, no box.
    private func row(
        title: String, artists: String, key: MusicalKey?, bpm: Double?, art: String?, action: @escaping () -> Void
    ) -> some View {
        let isCatalog = key == nil && bpm == nil
        return Button(action: action) {
            HStack(spacing: 12) {
                if isCatalog {
                    ArtworkView(template: art, size: 44, key: key, cornerRadius: 6)
                } else {
                    BoothStar(key: key, diameter: 7)
                        .frame(width: 26 * 0.6)
                        .frame(width: 26 - 12, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.booth((22 * metrics.scale).rounded(), weight: .semibold))
                        .foregroundStyle(Color.boothInk)
                        .lineLimit(1)
                    Text(verbatim: artists)
                        .font(.booth((17 * metrics.scale).rounded()))
                        .foregroundStyle(Color.boothInk2)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let key {
                    BoothKeyCode(key: key, size: (17 * metrics.scale).rounded())
                }
                BoothBPM(bpm: bpm, size: (17 * metrics.scale).rounded())
            }
            .frame(maxWidth: .infinity, minHeight: max(64, 64 * metrics.scale), alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // One stop that says the key and tempo in words: it read the code and a bare number.
        .accessibilityLabel(Text(verbatim: spokenRow(title: title, artists: artists, key: key, bpm: bpm)))
        .accessibilityInputLabels([Text(verbatim: title)])
    }

    private func spokenRow(title: String, artists: String, key: MusicalKey?, bpm: Double?) -> String {
        var parts = [title, artists]
        if let key { parts.append(KeyName.accessibilityLabel(key)) }
        if bpm != nil { parts.append(BPMText.accessibilityLabel(bpm)) }
        return parts.joined(separator: ", ")
    }

    private func searchCatalog(_ query: String, libraryHasResults: Bool) async {
        // Booth on the sample sky finds the sample's songs only: Apple Music's are real songs, theirs, and never go
        // into the sample (docs/design/sample-sky.md).
        guard query.count >= 2, !libraryHasResults, !library.isSample else {
            if !catalog.results.isEmpty { catalog = ("", []) }
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        // With a song on Now, a fuller page gives its kind of music more to choose from (as in Into).
        let found = (try? await appleMusic.search(query, limit: context.isEmpty ? 12 : 25)) ?? []
        guard !Task.isCancelled else { return }
        catalog = (query, BoothRequestRank.rerank(CatalogMatcher.rank(query, found), context: context).map(\.candidate))
    }

    /// An Apple Music song: into the library, then picked as the song it landed on.
    private func add(_ candidate: CatalogCandidate) {
        let song = Song(candidate: candidate, origin: SongOrigin(kind: .search, raw: trimmed))
        guard let landed = actions.addSongs([song])?[song.id] else { return }
        onPick(landed)
    }
}

/// Request as a sheet: the search, focused, on Booth's black.
struct BoothRequestSheet: View {
    let metrics: BoothMetrics
    var context = IntoContext(families: [])
    let onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(.boothRequest)
                    .font(.booth(metrics.secondary, weight: .bold))
                    .foregroundStyle(Color.boothInk)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                BoothCloseButton { dismiss() }
            }
            BoothSearch(metrics: metrics, hint: .boothRequestHint, context: context) { id in
                onPick(id)
                dismiss()
            }
        }
        .padding(metrics.margin)
        .background(Color.boothBlack)
        .preferredColorScheme(.dark)
        #if os(macOS)
        .frame(width: 560, height: 640)
        #endif
    }
}
