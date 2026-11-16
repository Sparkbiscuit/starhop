import StarhopCore
import SwiftUI

/// Song (docs/design/m0-screens.md, Song): `.page` pushed on iPhone, `.inspector` on iPad and the Mac.
///
/// 1. The header: art, title, artist, album and year.
/// 2. Three actions: Preview, Show on Map, Apple Music.
/// 3. The stat strip, each value with its source.
/// 4. "Mixes Into" and "Comes From", each with its count, highest rated first.
/// 5. The song's notes, only when it has some.
///
/// One scroll view on every platform, drawn as inset groups over the night (or the light background). On
/// the page the title comes into the navigation bar once the header's title scrolls under it.
struct SongDetail: View {
    enum Layout: Sendable {
        case page
        case inspector
    }

    let id: String
    var layout: Layout

    @Environment(LibraryModel.self) private var library

    var body: some View {
        if let song = library.song(id) {
            SongScroll(song: song, links: SongLinks(song: song, library: library), layout: layout)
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
                    group(links.into, direction: .into, title: .songSectionMixesInto, empty: .songSectionEmptyAfter)
                        .padding(.top, 28)
                    group(links.from, direction: .from, title: .songSectionComesFrom, empty: .songSectionEmptyBefore)
                        .padding(.top, 24)
                    notes
                }
                .padding(.horizontal, margin)
                .padding(.top, Self.topPadding)
                .padding(.bottom, 24)
            }
            .background(Color.nightNavy)
            #if os(iOS)
            // At accessibility sizes a hard edge under the bar, so the big inline title never sits on the
            // actions scrolling beneath; otherwise the system's soft edge, which fades the art under the
            // back button rather than slicing it.
            .scrollEdgeEffectStyle(layout == .page && dynamicTypeSize.isAccessibilitySize ? .hard : .automatic, for: .top)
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

    private func group(
        _ links: [SongLinks.Link], direction: TransitionRow.Direction,
        title: LocalizedStringResource, empty: LocalizedStringResource
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SongSectionHeader(title: title, count: links.count)
                .padding(.leading, 4)
            VStack(spacing: 0) {
                if links.isEmpty {
                    Text(empty)
                        .font(.body)
                        .foregroundStyle(.ink2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                } else {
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
                }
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
                }
        } else {
            content
        }
    }
}
#endif
