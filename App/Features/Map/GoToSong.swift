import StarhopCore
import SwiftUI

/// Go to Song (⌘K; docs/design/m0-screens.md, Map): a sheet on iPhone with the search field focused and a
/// "Recent" section, a 360×440 popover on iPad and the Mac. It matches title and artist, ignoring accents,
/// the title that is the query first (`GoToSongSearch`); a key ("8A", "Am") or a tempo puts those songs
/// first.
///
/// Return picks the highlighted row: the first result as you type, drawn in `surface3`, which Up and Down
/// move (Mac gate: nothing showed which song Return would take). On Recent and the library, Down starts
/// at the top.
struct GoToSongView: View {
    enum Style {
        case sheet
        case popover
    }

    let style: Style
    let onPick: (String) -> Void

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var isSearchPresented = true
    /// The row Return picks, as an index into `rows`: nil until Down on Recent and the library.
    @State private var highlight: Int?
    @FocusState private var isFieldFocused: Bool

    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private var results: [Song] {
        MapText.search(library.songs, query: query)
    }

    /// Songs this window was focused on lately, newest first, without the current focus.
    private var recent: [Song] {
        var seen: Set<String> = app.focusID.map { [$0] } ?? []
        var songs: [Song] = []
        for id in app.backHistory.reversed() + app.forwardHistory where seen.insert(id).inserted {
            if let song = library.song(id) { songs.append(song) }
            if songs.count == 6 { break }
        }
        return songs
    }

    /// Every row the list shows, top to bottom: the results, or Recent then the library.
    private var rows: [Song] {
        isSearching ? results : recent + library.songs
    }

    var body: some View {
        Group {
            switch style {
            case .sheet: sheet
            case .popover: popover
            }
        }
        .onChange(of: query, initial: true) {
            highlight = isSearching ? 0 : nil
        }
        .onAppear {
            app.isEditingText = true
            #if DEBUG
            if let debugQuery = DebugLaunch.goToSongQuery { query = debugQuery }
            #endif
        }
        .onDisappear { app.isEditingText = false }
    }

    // MARK: - iPhone

    private var sheet: some View {
        NavigationStack {
            list
                .navigationTitle(Text(.mapGoToTitle))
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                .searchable(
                    text: $query, isPresented: $isSearchPresented,
                    placement: .navigationBarDrawer(displayMode: .always), prompt: Text(.mapGoToPrompt)
                )
                .modifier(NamesField())
                #endif
                .onSubmit(of: .search) { pickHighlighted() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
        .modifier(HighlightKeys(move: moveHighlight))
    }

    // MARK: - iPad and Mac

    private var popover: some View {
        #if os(iOS)
        NavigationStack {
            list
                .navigationTitle(Text(.mapGoToTitle))
                .navigationBarTitleDisplayMode(.inline)
                .searchable(
                    text: $query, isPresented: $isSearchPresented,
                    placement: .navigationBarDrawer(displayMode: .always), prompt: Text(.mapGoToPrompt)
                )
                .modifier(NamesField())
                .onSubmit(of: .search) { pickHighlighted() }
        }
        .modifier(HighlightKeys(move: moveHighlight))
        // 440 tall when there's room; when the on-screen keyboard shortens the popover the list gives way and
        // the field stays under the title (art-gaps 3).
        .frame(width: 360)
        .frame(minHeight: 240, idealHeight: 440, maxHeight: 440)
        #else
        VStack(spacing: 0) {
            TextField(text: $query, prompt: Text(.mapGoToPrompt)) {
                Text(.mapGoToTitle)
            }
            .textFieldStyle(.roundedBorder)
            .controlSize(.large)
            .modifier(NamesField())
            .focused($isFieldFocused)
            .onSubmit { pickHighlighted() }
            .modifier(HighlightKeys(move: moveHighlight))
            .padding(12)
            Divider()
            list
        }
        .frame(width: 360, height: 440)
        .onAppear { isFieldFocused = true }
        #endif
    }

    // MARK: - The list

    @ViewBuilder
    private var list: some View {
        let results = isSearching ? results : []
        let recent = isSearching ? [] : recent
        ScrollViewReader { proxy in
            List {
                if isSearching {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, song in
                        row(song, index: index)
                    }
                } else {
                    if !recent.isEmpty {
                        Section {
                            ForEach(Array(recent.enumerated()), id: \.element.id) { index, song in
                                row(song, index: index)
                            }
                        } header: {
                            Text(.mapGoToRecent)
                                .nightListHeader()
                        }
                    }
                    Section {
                        ForEach(Array(library.songs.enumerated()), id: \.element.id) { index, song in
                            row(song, index: recent.count + index)
                        }
                    } header: {
                        Text(.sectionLibrary)
                            .nightListHeader()
                    }
                }
            }
            .listStyle(.plain)
            #if os(iOS)
            // The night, as the song picker's list is: the system's grey sheet showed under it on iPhone.
            .scrollContentBackground(.hidden)
            .background(Color.nightNavy)
            #endif
            .onChange(of: highlight) { _, index in
                // Up and Down keep the highlighted row in view.
                if let index { proxy.scrollTo(index) }
            }
        }
        .overlay {
            if isSearching && results.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
    }

    private func row(_ song: Song, index: Int) -> some View {
        let isHighlighted = highlight == index
        return Button {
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(HighlightFill(isOn: isHighlighted))
        .listRowSeparatorTint(.hairline)
        .accessibilityElement(children: .combine)
        .accessibilityInputLabels([Text(verbatim: song.display.title)])
        // VoiceOver and the UI tests hear which row Return takes.
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .id(index)
    }

    /// Up and Down: the highlight moves one row, and stops at the ends. With nothing highlighted, either
    /// starts at the top.
    private func moveHighlight(by step: Int) -> KeyPress.Result {
        let count = rows.count
        guard count > 0 else { return .ignored }
        guard let current = highlight else {
            highlight = 0
            return .handled
        }
        highlight = min(max(current + step, 0), count - 1)
        return .handled
    }

    /// Return: the highlighted row, or else the first result.
    private func pickHighlighted() {
        let rows = rows
        if let highlight, rows.indices.contains(highlight) {
            pick(rows[highlight].id)
        } else if isSearching, let first = rows.first {
            pick(first.id)
        }
    }

    private func pick(_ id: String) {
        dismiss()
        app.isGoToSongPresented = false
        onPick(id)
    }
}

/// The search field takes names as typed: no autocorrection or capitals. With them, on iPad the first
/// Return after "spring" only turned it into "Spring", and picked nothing.
private struct NamesField: ViewModifier {
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
        #else
        content
            .autocorrectionDisabled()
        #endif
    }
}

/// Up and Down for Go to Song's highlight, on the search field (the Mac) or round the whole sheet or
/// popover (iPhone and iPad, where the system's search field has the keys and passes these two on).
private struct HighlightKeys: ViewModifier {
    let move: (Int) -> KeyPress.Result

    func body(content: Content) -> some View {
        content
            .onKeyPress(.downArrow) { move(1) }
            .onKeyPress(.upArrow) { move(-1) }
    }
}

/// The highlighted row's fill, `surface3`: inset with rounded corners on the Mac, as its own lists draw a
/// selection, and edge to edge on iPhone and iPad. Nothing on the other rows.
private struct HighlightFill: View {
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
