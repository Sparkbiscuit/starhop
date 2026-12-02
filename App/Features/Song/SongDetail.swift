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
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .fontWeight(.bold)
                .foregroundStyle(Color.primary)
            Text(verbatim: count.formatted())
                .monospacedDigit()
                .foregroundStyle(.ink2)
        }
        .font(.title3)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The page and the inspector: the header, the actions and the strip, then the inset groups, in a scroll
/// view. It draws the inset grouped look itself rather than using `List`: Liquid Glass inside a list cell
/// leaves a grey box at the cell's edges in light mode, and a list tints its rows' text.
private struct SongScroll: View {
    #if DEBUG
    private static let mixesIntoID = "take.mixesInto"
    #endif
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
                        .padding(.top, layout == .page ? 18 : 14)
                    StatStrip(song: song)
                        .padding(.top, 18)
                        .id(Self.stripID)
                    group(
                        links.into, direction: .into, title: .songSectionMixesInto,
                        add: SongAddRow(title: .commandAddNext, identifier: "song.add.next") {
                            app.requestPicker(.next(from: song.id))
                        }
                    )
                    .padding(.top, 28)
                    #if DEBUG
                    .id(Self.mixesIntoID)
                    #endif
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
            .scrollEdgeEffectStyle(layout == .page && (sizeClass == .compact || dynamicTypeSize.isAccessibilitySize) ? .hard : .automatic, for: .top)
            #endif
            .onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { _, offset in
                scrolled = offset
            }
            #if DEBUG
            .onChange(of: TakeDirector.selected?.mixesIntoScrollSeconds) { _, seconds in
                guard song.id == "demo:glasshouse", let seconds else { return }
                withAnimation(.easeInOut(duration: seconds)) {
                    proxy.scrollTo(Self.mixesIntoID, anchor: .top)
                }
            }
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

    /// A section: its header, its rows on the night with no card or divider (rows.md, 4), each opening its
    /// transition, then the add row. An empty section is the header and the add row.
    private func group(
        _ links: [SongLinks.Link], direction: TransitionRow.Direction,
        title: LocalizedStringResource, add: SongAddRow
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SongSectionHeader(title: title, count: links.count)
            VStack(spacing: 0) {
                ForEach(links) { link in
                    TransitionRow(transition: link.transition, other: link.other, direction: direction)
                        .buttonStyle(RowButtonStyle())
                }
                add
                    .buttonStyle(RowButtonStyle())
                    .padding(.top, links.isEmpty ? 0 : 2)
            }
        }
    }

    /// The song's notes: the text on the night under its header, no box.
    @ViewBuilder
    private var notes: some View {
        let notes = song.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(.songSectionNotes)
                    .font(.title3.bold())
                    .foregroundStyle(Color.primary)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: notes)
                    .font(.body)
                    .foregroundStyle(Color.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 28)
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
/// nothing fits. A row's context menu shares the pair as an image (docs/design/pair-card.md, 1).
private struct SongTryNext: View {
    let song: Song
    /// Songs this one already mixes into.
    let linked: Set<String>

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    @Environment(\.isSampleSky) private var isSampleSky
    @ScaledMetric(relativeTo: .subheadline) private var artistSize: CGFloat = 14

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
            VStack(alignment: .leading, spacing: 4) {
                Text(.songSectionTryNext)
                    .font(.title3.bold())
                    .foregroundStyle(Color.primary)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(suggestions) { suggestion in
                        row(suggestion)
                    }
                }
            }
            .padding(.top, 28)
        }
    }

    /// The Mixes Into row, with the band line where its relation and rating would be (rows.md, 4): the art,
    /// the names, "Should work: 115 to 128 BPM …"; trailing, the key's code and BPM. On the night, no card.
    private func row(_ suggestion: MixSuggestion) -> some View {
        let other = suggestion.song
        let stacked = dynamicTypeSize.isAccessibilitySize
        return Button {
            app.requestJot(AppModel.JotRequest(fromSongID: song.id, toSongID: other.id))
        } label: {
            HStack(alignment: stacked ? .top : .center, spacing: 12) {
                Color.clear
                    .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    if stacked {
                        names(other)
                        SongFactsLine(song: other)
                    } else {
                        // The names beside the key and BPM while the title fits there in two lines and the
                        // artists in one, or are left out anyway; else the key and BPM go under names that wrap
                        // (whole-names.md).
                        WholeNamesFit(credits: [WholeCreditCheck(text: other.display.artists, font: .system(size: artistSize))]) { leftOut in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    // Two lines for the title beside the key and BPM: in the iPad's inspector one
                                    // line was predicted cut at the larger sizes ("Glass Elevator", the audit,
                                    // 2026-11-28).
                                    WholeTitle(other.display.title, weight: .semibold, idealLines: 2)
                                        .foregroundStyle(Color.primary)
                                    WholeCredit(other.display.artists, font: .system(size: artistSize))
                                        .foregroundStyle(Color.ink2)
                                        .wholeIdealWidth(ignored: leftOut.contains(0))
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                SongRowFacts(song: other)
                                    .fixedSize()
                            }
                        } stacked: {
                            VStack(alignment: .leading, spacing: 2) {
                                names(other)
                                SongFactsLine(song: other)
                                    .padding(.top, 2)
                            }
                        }
                    }
                    MixCheckSummary(result: suggestion.result, from: song, to: other)
                        .padding(.top, 1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 9)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spokenLabel(suggestion)))
        .accessibilityInputLabels([Text(verbatim: other.display.title)])
        .accessibilityAddTraits(.isButton)
        // The combined element's own press, which a combined element loses (BoothOptionCard has the story).
        .accessibilityAction {
            app.requestJot(AppModel.JotRequest(fromSongID: song.id, toSongID: other.id))
        }
        .accessibilityAction(named: Text(.songTryNextJot(other.display.title))) {
            app.requestJot(AppModel.JotRequest(fromSongID: song.id, toSongID: other.id))
        }
        .accessibilityIdentifier("song.tryNext.\(other.id)")
        .contextMenu { shareAsImage(suggestion) }
        .overlay(alignment: .leading) {
            PreviewButton(song: other, style: .artwork, artSize: 44, isListRow: true)
        }
    }

    /// The title whole over the artists: two lines of them at most at every size, else none.
    private func names(_ other: Song) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            WholeTitle(other.display.title, weight: .semibold)
                .foregroundStyle(Color.primary)
            WholeCredit(other.display.artists, font: .system(size: artistSize))
                .foregroundStyle(Color.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Share as Image: the pair card, with the row's own band and reason, free. Nothing renders until the share
    /// sheet asks for the file, so opening the menu costs nothing. Not in the sample sky, which nothing shares
    /// from (docs/design/sample-sky.md), so there the row has no menu.
    @ViewBuilder
    private func shareAsImage(_ suggestion: MixSuggestion) -> some View {
        if !isSampleSky, let card = PairCard(from: song, to: suggestion.song, result: suggestion.result) {
            let file = PairCardFile(card: card, library: library, locale: locale)
            ShareLink(item: file, message: file.message, preview: file.preview) {
                Label { Text(.pairCardShare) } icon: { Image(systemName: "square.and.arrow.up") }
            }
            .accessibilityIdentifier("song.tryNext.shareAsImage")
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
