import StarhopCore
import SwiftUI

/// Go to Song for an idea (docs/design/m1-screens.md, Ideas): the idea's words in the search field and the
/// songs that match under them, opened from a tap on the idea. Picking one takes you to that song on the
/// map, as Go to Song (⌘K) does. It's a sheet on iPhone and a 360×440 popover on iPad and the Mac, built
/// like the map's `GoToSongView` (same ranking, `GoToSongSearch`, and the same rows), but starting from a
/// query instead of Recent.
///
/// The query is the idea's text with →, × and ? taken out (`query(for:)`, the web's rule), so "Radw → Joost?"
/// searches "Radw Joost". It's editable. With the field cleared the whole library shows. On the Mac the
/// field is focused, the first row is highlighted in `surface3`, Up and Down move the highlight and Return
/// picks it; on iPhone and iPad Return in the field picks the first result.
struct IdeaLookup: View {
    enum Style {
        case sheet
        case popover
    }

    let style: Style
    let onPick: (String) -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var query: String
    #if os(macOS)
    /// The row Return picks, an index into the rows.
    @State private var highlight = 0
    @FocusState private var isFieldFocused: Bool
    #endif

    init(idea text: String, style: Style, onPick: @escaping (String) -> Void) {
        self.style = style
        self.onPick = onPick
        _query = State(initialValue: Self.query(for: text))
    }

    /// An idea's text as a search: →, × and ? become spaces (the web's rule), runs of spaces become one,
    /// and the ends are trimmed.
    static func query(for text: String) -> String {
        let spaced = text.map { "→×?".contains($0) ? " " : $0 }
        return String(spaced).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var rows: [Song] {
        isSearching ? GoToSongSearch.results(library.songs, query: query) : library.songs
    }

    var body: some View {
        let rows = rows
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
    private func phone(_ rows: [Song]) -> some View {
        NavigationStack {
            list(rows)
                .navigationTitle(Text(.mapGoToTitle))
                .navigationBarTitleDisplayMode(.inline)
                .searchable(
                    text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(.mapGoToPrompt)
                )
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit(of: .search) {
                    if isSearching, let first = rows.first { pick(first.id) }
                }
                .toolbar {
                    if style == .sheet {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { dismiss() }
                        }
                    }
                }
        }
        .modifier(PopoverSize(isOn: style == .popover))
    }
    #endif

    // MARK: - Mac

    #if os(macOS)
    private func mac(_ rows: [Song]) -> some View {
        VStack(spacing: 0) {
            TextField(text: $query, prompt: Text(.mapGoToPrompt)) {
                Text(.mapGoToTitle)
            }
            .textFieldStyle(.roundedBorder)
            .controlSize(.large)
            .autocorrectionDisabled()
            .focused($isFieldFocused)
            .onSubmit {
                if rows.indices.contains(highlight) { pick(rows[highlight].id) }
            }
            .onKeyPress(.downArrow) { moveHighlight(by: 1, count: rows.count) }
            .onKeyPress(.upArrow) { moveHighlight(by: -1, count: rows.count) }
            .padding(12)
            Divider()
            list(rows)
        }
        .frame(width: 360, height: 440)
        .onAppear { isFieldFocused = true }
        .onChange(of: query) { highlight = 0 }
    }

    private func moveHighlight(by step: Int, count: Int) -> KeyPress.Result {
        guard count > 0 else { return .ignored }
        highlight = min(max(highlight + step, 0), count - 1)
        return .handled
    }
    #endif

    // MARK: - The list

    private func list(_ rows: [Song]) -> some View {
        ScrollViewReader { proxy in
            List {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, song in
                    row(song, isHighlighted: isHighlighted(index))
                        .id(song.id)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.nightNavy)
            #if os(macOS)
            .onChange(of: highlight) { _, index in
                // Up and Down keep the highlighted row in view.
                if rows.indices.contains(index) { proxy.scrollTo(rows[index].id) }
            }
            #endif
        }
        .overlay {
            if isSearching && rows.isEmpty {
                ContentUnavailableView.search(text: query.trimmingCharacters(in: .whitespacesAndNewlines))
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

    private func row(_ song: Song, isHighlighted: Bool) -> some View {
        Button {
            pick(song.id)
        } label: {
            HStack(spacing: 12) {
                ArtworkView(template: song.artworkURL, size: 36, key: song.effectiveKey)
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: song.display.title)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(verbatim: song.display.artists)
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                KeyBadge(song.effectiveKey, size: .small, songID: song.id)
                    .frame(width: 34, alignment: .trailing)
                BPMText(song.effectiveBPM, style: .compactWhole)
                    .font(.subheadline)
                    .frame(width: 48, alignment: .trailing)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(LookupHighlight(isOn: isHighlighted))
        .listRowSeparatorTint(Color.hairline)
        .accessibilityElement(children: .combine)
        // VoiceOver and the UI tests hear which row Return takes.
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .accessibilityIdentifier("ideas.lookup.row.\(song.id)")
    }

    private func pick(_ id: String) {
        dismiss()
        onPick(id)
    }
}

/// The popover's size on iPad; the sheet fills what it's given.
private struct PopoverSize: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn {
            content.frame(width: 360, height: 440)
        } else {
            content
        }
    }
}

/// The highlighted row's fill, `surface3`: inset with rounded corners on the Mac, as its own lists draw a
/// selection. Nothing on the other rows.
private struct LookupHighlight: View {
    let isOn: Bool

    var body: some View {
        if isOn {
            #if os(macOS)
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.surface3)
                .padding(.horizontal, 6)
            #else
            Rectangle()
                .fill(Color.surface3)
            #endif
        }
    }
}
