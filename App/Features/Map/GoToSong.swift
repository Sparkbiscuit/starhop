import StarhopCore
import SwiftUI

/// Go to Song (⌘K; docs/design/m0-screens.md, Map): a sheet on iPhone with the search field focused and a
/// "Recent" section, a 360×440 popover on iPad and the Mac. It matches title and artist, ignoring accents;
/// a key ("8A", "Am") or a tempo puts those songs first. Return picks the first result.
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
    @FocusState private var isFieldFocused: Bool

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

    var body: some View {
        Group {
            switch style {
            case .sheet: sheet
            case .popover: popover
            }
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
                #endif
                .onSubmit(of: .search) { pickFirst() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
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
                .onSubmit(of: .search) { pickFirst() }
        }
        .frame(width: 360, height: 440)
        #else
        VStack(spacing: 0) {
            TextField(text: $query, prompt: Text(.mapGoToPrompt)) {
                Text(.mapGoToTitle)
            }
            .textFieldStyle(.roundedBorder)
            .controlSize(.large)
            .focused($isFieldFocused)
            .onSubmit { pickFirst() }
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
        let results = results
        List {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                let recent = recent
                if !recent.isEmpty {
                    Section {
                        ForEach(recent) { row($0) }
                    } header: {
                        Text(.mapGoToRecent)
                    }
                }
                Section {
                    ForEach(library.songs) { row($0) }
                } header: {
                    Text(.sectionLibrary)
                }
            } else {
                ForEach(results) { row($0) }
            }
        }
        .listStyle(.plain)
        .overlay {
            if !query.trimmingCharacters(in: .whitespaces).isEmpty && results.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
    }

    private func row(_ song: Song) -> some View {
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
                KeyBadge(song.effectiveKey, size: .small)
                    .frame(width: 34, alignment: .trailing)
                BPMText(song.effectiveBPM)
                    .font(.subheadline)
                    .frame(width: 48, alignment: .trailing)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func pickFirst() {
        if let first = results.first { pick(first.id) }
    }

    private func pick(_ id: String) {
        dismiss()
        app.isGoToSongPresented = false
        onPick(id)
    }
}
