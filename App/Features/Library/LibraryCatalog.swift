import StarhopCore
import SwiftUI

/// Apple Music in the Library's search (Nick, 2026-11-17: "I can't search up a song while I'm in my
/// library and add it to the library from the Apple Music Catalog"). While a search is on, the catalog's
/// songs that aren't in the library yet show under the library's own: a section of the list on iPhone, a
/// panel under the table on iPad and the Mac. Each has its preview and Add, which puts it in the library
/// (one undo step) with its art; its BPM, key and energy come from the preview's analysis.
@MainActor @Observable
final class LibraryCatalogSearch {
    private(set) var query = ""
    private(set) var results: [CatalogCandidate] = []
    private(set) var isSearching = false

    /// Searches a beat after the text settles; empty or one-letter text clears the results.
    func search(_ text: String, in music: AppleMusic) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            query = ""
            results = []
            isSearching = false
            return
        }
        isSearching = true
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        let found = (try? await music.search(trimmed, limit: 15)) ?? []
        guard !Task.isCancelled else { return }
        query = trimmed
        results = CatalogMatcher.rank(trimmed, found).map(\.candidate)
        isSearching = false
    }

    /// The results that aren't in the library, by Apple Music ID.
    func notInLibrary(_ songs: [Song], limit: Int = 8) -> [CatalogCandidate] {
        let have = Set(songs.compactMap(\.appleMusicId))
        return Array(results.filter { !have.contains($0.appleMusicId) }.prefix(limit))
    }
}

/// One Apple Music song in the Library's search: its art (which plays the preview), title and artist, and
/// Add. Once added it says so, and the song is in the list above.
struct CatalogSongRow: View {
    let candidate: CatalogCandidate
    let onAdd: () -> Void

    @Environment(LibraryModel.self) private var library

    private var isAdded: Bool {
        library.song(SongID.appleMusic(candidate.appleMusicId)) != nil
            || library.songs.contains { $0.appleMusicId == candidate.appleMusicId }
    }

    var body: some View {
        HStack(spacing: 12) {
            PreviewButton(song: Song(candidate: candidate), style: .artwork, artSize: 44, isListRow: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: candidate.title)
                    .font(.body)
                    .lineLimit(1)
                Text(verbatim: candidate.artist)
                    .font(.subheadline)
                    .foregroundStyle(.ink2)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if isAdded {
                Image(systemName: "checkmark.circle")
                    .font(.title2)
                    .foregroundStyle(.ink2)
                    .frame(width: 44, height: 44)
                    .accessibilityLabel(Text(.libraryCatalogAdded))
            } else {
                // As Music does in its own search: the glyph alone (nav gate, note 6).
                Button(action: onAdd) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.hierarchical)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.goldText)
                .accessibilityLabel(Text(.libraryCatalogAdd))
                // Which song it adds, as a row's art says whose preview it plays: "Add, Wasted".
                .accessibilityValue(Text(verbatim: candidate.title))
                .accessibilityIdentifier("library.catalog.add.\(candidate.appleMusicId)")
            }
        }
        .frame(minHeight: 60)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.catalog.row.\(candidate.appleMusicId)")
    }
}

/// The header over Apple Music's songs: "Apple Music", and a spinner while it looks.
struct CatalogSectionHeader: View {
    let isSearching: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(.libraryCatalogSection)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.ink2)
                .textCase(nil)
            if isSearching {
                ProgressView()
                    .controlSize(.small)
            }
            Spacer(minLength: 0)
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// iPad and the Mac: Apple Music's songs in a panel under the table while a search is on.
struct LibraryCatalogPanel: View {
    let search: LibraryCatalogSearch
    var limit = 4
    let onAdd: (CatalogCandidate) -> Void

    @Environment(LibraryModel.self) private var library

    var body: some View {
        let results = search.notInLibrary(library.songs, limit: limit)
        if !results.isEmpty || search.isSearching {
            VStack(alignment: .leading, spacing: 4) {
                CatalogSectionHeader(isSearching: search.isSearching)
                    .padding(.top, 10)
                ForEach(results, id: \.appleMusicId) { candidate in
                    CatalogSongRow(candidate: candidate) { onAdd(candidate) }
                    if candidate.appleMusicId != results.last?.appleMusicId {
                        Divider().overlay(Color.hairline)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 10)
            .background(Color.surface1)
            .overlay(alignment: .top) {
                Rectangle().fill(Color.hairline).frame(height: 1)
            }
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
