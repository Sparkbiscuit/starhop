import StarhopCore
import SwiftUI

/// Song (docs/design/m0-screens.md, Song): `.page` pushed on iPhone, `.inspector` on iPad and the Mac.
///
/// 1. The header: art, title, artist, album and year.
/// 2. Three actions: Preview, Show on Map, Apple Music.
/// 3. The stat strip, each value with its source.
/// 4. "Mixes Into" and "Comes From", each with its count, highest rated first, and each ending in an add
///    row ("Add Next…", "Add Before…") that opens the Song Picker. A row opens its transition.
/// 5. "Try Next": up to five songs the mix check says could come next and that this one doesn't mix into
///    yet, each with its band and line. A tap opens Jot a Transition with both songs in.
/// 6. The song's notes, only when it has some.
///
/// One scroll view on every platform, drawn as inset groups over the night (or the light background). On
/// the page the title comes into the navigation bar once the header's title scrolls under it, and Add to
/// Set sits in the bar's trailing corner (iPhone).
struct SongDetail: View {
    enum Layout: Sendable {
        case page
        case inspector
    }

    let id: String
    var layout: Layout

    @Environment(LibraryModel.self) private var library
    @Environment(CatalogBackfillQueue.self) private var backfill
    @Environment(AppModel.self) private var app
    /// Whether the song has been in the library since this page opened, so a song that's gone can close it.
    @State private var wasPresent = false

    var body: some View {
        // A song the Apple Music backfill moved to its am: ID while this page was open is followed there: by
        // the aliases a re-key leaves (so one that arrives by sync counts too, not only this device's own
        // moves), and by this device's own moves in case they're a beat ahead of the library's read.
        let song = (library.liveSongID(for: id) ?? backfill.moved[id].flatMap(library.liveSongID(for:))).flatMap { library.song($0) }
        Group {
            if let song {
                SongScroll(song: song, links: SongLinks(song: song, library: library), layout: layout)
            } else {
                Color.nightNavy
            }
        }
        // Another device deleted the song while its page was up: the page (or the inspector) goes, as the
        // set page's does when its set is deleted, rather than staying blank.
        .onChange(of: song != nil, initial: true) { _, isPresent in
            if isPresent {
                wasPresent = true
            } else if wasPresent {
                app.closeSong(id)
            }
        }
    }
}

/// A song's saved transitions, each with the song at the other end, best first (the graph's order: rating,
/// then starred, then oldest). A transition whose other song isn't in the library is left out.
struct SongLinks {
    struct Link: Identifiable {
        let transition: StarhopCore.Transition
        let other: Song

        var id: String { transition.id }
    }

    let into: [Link]
    let from: [Link]

    @MainActor
    init(song: Song, library: LibraryModel) {
        into = library.graph.outEdges(song.id).compactMap { edge in
            library.song(edge.to).map { Link(transition: edge.transition, other: $0) }
        }
        from = library.graph.inEdges(song.id).compactMap { edge in
            library.song(edge.from).map { Link(transition: edge.transition, other: $0) }
        }
    }
}

/// A section's title and count: "Mixes Into 2".
struct SongSectionHeader: View {
    let title: LocalizedStringResource
    let count: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .foregroundStyle(Color.primary)
            Text(verbatim: count.formatted())
                .monospacedDigit()
                .foregroundStyle(.ink2)
        }
        .font(.headline)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The page and the inspector: the header, the actions and the strip, then the inset groups, in a scroll
/// view. It draws the inset grouped look itself rather than using `List`: Liquid Glass inside a list cell
/// leaves a grey box at the cell's edges in light mode, and a list tints its rows' text.
private struct SongScroll: View {
    let song: Song
    let links: SongLinks
    let layout: SongDetail.Layout

    @Environment(AppModel.self) private var app
    /// The header title's bottom edge, measured in the header.
    @State private var titleBottom: CGFloat = .infinity
    /// How far the page has scrolled from the top.
    @State private var scrolled: CGFloat = 0
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #endif

    private static let stripID = "stat-strip"
    private static let topPadding: CGFloat = 12

    /// 16 on iPhone, 20 on iPad and the Mac (docs/design/m0-screens.md, Shape).
    private var margin: CGFloat {
        #if os(iOS)
        sizeClass == .compact ? 16 : 20
        #else
        20
        #endif
    }

    /// The header's title has gone under the navigation bar.
    private var showsInlineTitle: Bool {
        layout == .page && scrolled > titleBottom + Self.topPadding
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SongHeader(song: song, layout: layout) { bottom in
                        titleBottom = bottom
                    }
                    SongActions(song: song)
                        .padding(.top, layout == .page ? 20 : 16)
                    StatStrip(song: song)
                        .padding(.top, 14)
                        .id(Self.stripID)
                    group(
                        links.into, direction: .into, title: .songSectionMixesInto,
                        add: SongAddRow(title: .commandAddNext, identifier: "song.add.next") {
                            app.requestPicker(.next(from: song.id))
                        }
                    )
                    .padding(.top, 28)
                    group(
                        links.from, direction: .from, title: .songSectionComesFrom,
                        add: SongAddRow(title: .commandAddBefore, identifier: "song.add.before") {
                            app.requestPicker(.before(to: song.id))
                        }
                    )
                    .padding(.top, 24)
                    SongTryNext(song: song, linked: Set(links.into.map(\.other.id)))
                    notes
                }
                .padding(.horizontal, margin)
                .padding(.top, Self.topPadding)
                .padding(.bottom, 24)
            }
            .background(Color.nightNavy)
            #if os(iOS)
            // A hard edge under the iPhone's bar (usability-2 gate, 3): with the soft one, the gold Preview tile
            // glowed through the ‹ glass as the page scrolled, so ‹ read as gold and selected, and Show in Star
            // Map ghosted under the title. Elsewhere a hard edge at accessibility sizes only, so the big inline
            // title never sits on the actions beneath.
            .scrollEdgeEffectStyle(layout == .page && (UIDevice.current.userInterfaceIdiom == .phone || dynamicTypeSize.isAccessibilitySize) ? .hard : .automatic, for: .top)
            #endif
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { _, offset in
                scrolled = offset
            }
            #if DEBUG
            .task {
                guard DebugLaunch.songScrollsToSections else { return }
                try? await Task.sleep(for: .milliseconds(700))
                proxy.scrollTo(Self.stripID, anchor: .top)
            }
            #endif
        }
        #if os(iOS)
        .modifier(PageChrome(song: song, layout: layout, showsInlineTitle: showsInlineTitle))
        #endif
    }

    /// A section: its rows, each opening its transition, then the add row. An empty section is the add row
    /// alone.
    private func group(
        _ links: [SongLinks.Link], direction: TransitionRow.Direction,
        title: LocalizedStringResource, add: SongAddRow
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SongSectionHeader(title: title, count: links.count)
                .padding(.leading, 4)
            VStack(spacing: 0) {
                ForEach(Array(links.enumerated()), id: \.element.id) { index, link in
                    if index > 0 {
                        Rectangle()
                            .fill(Color.hairline)
                            .frame(height: 1)
                            .padding(.leading, 12 + 44 + 12)
                    }
                    TransitionRow(transition: link.transition, other: link.other, direction: direction)
                        .buttonStyle(RowButtonStyle())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                }
                if !links.isEmpty {
                    Rectangle()
                        .fill(Color.hairline)
                        .frame(height: 1)
                        .padding(.leading, 12 + 44 + 12)
                }
                add
                    .buttonStyle(RowButtonStyle())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
            }
            .groupBackground()
        }
    }

    @ViewBuilder
    private var notes: some View {
        let notes = song.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(.songSectionNotes)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: notes)
                    .font(.body)
                    .foregroundStyle(Color.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .groupBackground()
            }
            .padding(.top, 24)
        }
    }
}

private extension View {
    /// An inset group: `surface1` with a hairline, corners like the stat strip's.
    func groupBackground() -> some View {
        background(Color.surface1, in: .rect(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.hairline, lineWidth: 1)
            }
    }
}

/// The add row that ends a section (docs/design/m1-screens.md, Song page and Library): `plus` and "Add
/// Next…" or "Add Before…" in `goldText`, opening the Song Picker. The glyph sits under the rows' art and
/// the words under their titles; at least 44pt tall.
private struct SongAddRow: View {
    let title: LocalizedStringResource
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
                    .frame(width: 44)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(Color.goldText)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(identifier)
    }
}

/// "Try Next" (docs/plans/sprint-2026-11-17.md, B): a few songs the mix check suggests after this one, not
/// already in Mixes Into, Should work and Needs a trick only, in `MixCheck.shippedRanking`'s order. Each row
/// is the other song's art (it previews), its title and artists, and the band with its line; a tap jots the
/// link, with Jot a Transition opening on both songs. Hints, never verdicts: the section is left out when
/// nothing fits.
private struct SongTryNext: View {
    let song: Song
    /// Songs this one already mixes into.
    let linked: Set<String>

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    static let limit = 5

    private var suggestions: [MixSuggestion] {
        MixCheck.ranked(after: song, among: library.songs, excluding: linked, context: library.mixContext)
            .lazy
            .filter { $0.result.band.isFit }
            .prefix(Self.limit)
            .map { $0 }
    }

    var body: some View {
        let suggestions = suggestions
        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(.songSectionTryNext)
                    .font(.headline)
                    .foregroundStyle(Color.primary)
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                        if index > 0 {
                            Rectangle()
                                .fill(Color.hairline)
                                .frame(height: 1)
                                .padding(.leading, 12 + 44 + 12)
                        }
                        row(suggestion)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                    }
                }
                .groupBackground()
            }
            .padding(.top, 24)
        }
    }

    private func row(_ suggestion: MixSuggestion) -> some View {
        let other = suggestion.song
        return Button {
            app.requestJot(AppModel.JotRequest(fromSongID: song.id, toSongID: other.id))
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Color.clear
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: other.display.title)
                        .font(.body)
                        .foregroundStyle(Color.primary)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    Text(verbatim: other.display.artists)
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                    // The whole reason at accessibility sizes, where three lines cut it in the inspector's narrow
                    // column (the bookmarks agent's audit, 2026-11-18).
                    MixCheckSummary(
                        result: suggestion.result, from: song, to: other,
                        lines: dynamicTypeSize.isAccessibilitySize ? 8 : 2
                    )
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "square.and.pencil")
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.goldText)
                    .frame(width: 28)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenLabel(suggestion)))
        .accessibilityAddTraits(.isButton)
        // The combined element's own press, which a combined element loses (BoothOptionCard has the story).
        .accessibilityAction {
            app.requestJot(AppModel.JotRequest(fromSongID: song.id, toSongID: other.id))
        }
        .accessibilityAction(named: Text(.songTryNextJot(other.display.title))) {
            app.requestJot(AppModel.JotRequest(fromSongID: song.id, toSongID: other.id))
        }
        .accessibilityIdentifier("song.tryNext.\(other.id)")
        .overlay(alignment: .leading) {
            PreviewButton(song: other, style: .artwork, artSize: 44)
        }
    }

    /// "Ritual, Tiësto. Should work. 115 to 128 BPM ..."
    private func spokenLabel(_ suggestion: MixSuggestion) -> String {
        let other = suggestion.song
        let names = [other.display.title, other.display.artists].filter { !$0.isEmpty }.joined(separator: ", ")
        return names + ". " + MixCheckText.spoken(suggestion.result, from: song, to: other)
    }
}

/// A transition row's button: `surface3` while pressed, and under the pointer on iPad and the Mac.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: Configuration
        @State private var isHovering = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.surface3.opacity(configuration.isPressed ? 1 : isHovering ? 0.6 : 0))
                }
                .padding(.horizontal, -6)
                .padding(.vertical, -4)
                .onHover { isHovering = $0 }
        }
    }
}

#if os(iOS)
/// The page's navigation bar: the title, shown inline once the header's title has scrolled away. The
/// inspector leaves the bar alone, so the Library's title stays.
private struct PageChrome: ViewModifier {
    let song: Song
    let layout: SongDetail.Layout
    let showsInlineTitle: Bool

    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(\.proGate) private var proGate

    func body(content: Content) -> some View {
        if layout == .page {
            content
                .navigationTitle(Text(verbatim: song.display.title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        Text(verbatim: song.display.title)
                            .font(.headline)
                            .lineLimit(1)
                            .opacity(showsInlineTitle ? 1 : 0)
                            .animation(Motion.standard, value: showsInlineTitle)
                            .accessibilityHidden(!showsInlineTitle)
                    }
                    // One More menu with words (usability-2, 9): a bare Add to Set glyph beside a More that held
                    // one item had been two half-answers.
                    ToolbarItem(placement: .primaryAction) {
                        BoothSongMoreMenu(songID: song.id) {
                            SongAddToSetMenu(songID: song.id, library: library, actions: actions, gate: proGate)
                        }
                    }
                }
        } else {
            content
        }
    }
}
#endif
