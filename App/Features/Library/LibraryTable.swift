import StarhopCore
import SwiftUI

/// The Library on iPad and the Mac (docs/design/m0-screens.md, Library): a table with Title (the art,
/// which plays the preview, and the artists beneath), BPM, Key, Energy, Links and Added. Rows are 52pt on
/// iPad and 40 on the Mac. A header sorts by its column and keeps `AppModel.sort` in step with the Sort
/// menu. Selecting a song opens the inspector; on the Mac a double click or Return shows it on the map.
///
/// On iPad the columns after Title have fixed widths (BPM 64, Key 64, Energy 120, Links 56, Added 80), and
/// Key and Links are centred so no two headers run together ("BPM Key"). When the inspector leaves too
/// little room for six, Energy steps aside first, then Added, then Links, so the table never scrolls
/// sideways; the inspector shows them all. A compact table (portrait, beside the inspector) shows its
/// first column alone, so that column carries the key and BPM. The Mac keeps all six and lets the table's
/// own column sizing handle a narrow window.
struct LibraryTable: View {
    let songs: [Song]

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewPlayer.self) private var player
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var width: CGFloat = 1000
    #endif

    #if os(macOS)
    private let artSize: CGFloat = 24
    private let rowHeight: CGFloat = 40
    private let keySize: KeyBadge.Size = .small
    #else
    private let artSize: CGFloat = 32
    private let rowHeight: CGFloat = 52
    private let keySize: KeyBadge.Size = .regular
    /// The widths below which Energy, then Added, then Links step aside.
    private let energyWidth: CGFloat = 700
    private let addedWidth: CGFloat = 570
    private let linksWidth: CGFloat = 480
    #endif

    private var showsEnergy: Bool {
        #if os(iOS)
        width >= energyWidth
        #else
        true
        #endif
    }

    private var showsAdded: Bool {
        #if os(iOS)
        width >= addedWidth
        #else
        true
        #endif
    }

    private var showsLinks: Bool {
        #if os(iOS)
        width >= linksWidth
        #else
        true
        #endif
    }

    var body: some View {
        ScrollViewReader { proxy in
            table
                #if os(iOS)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                #endif
                // Selecting a song opens the inspector; one selected from elsewhere (a transition in the
                // inspector, Show Song) scrolls into view.
                .onChange(of: app.selection) { _, selection in
                    guard selection.count == 1, let id = selection.first else { return }
                    app.isInspectorPresented = true
                    withAnimation(Motion.standard.current) { proxy.scrollTo(id) }
                }
                .task {
                    guard app.selection.count == 1, let id = app.selection.first else { return }
                    try? await Task.sleep(for: .milliseconds(300))
                    proxy.scrollTo(id, anchor: .center)
                }
        }
    }

    @ViewBuilder
    private var table: some View {
        @Bindable var app = app
        #if os(macOS)
        Table(songs, selection: $app.selection, sortOrder: sortOrder) {
            columns
        }
        .contextMenu(forSelectionType: String.self) { ids in
            menu(ids)
        } primaryAction: { ids in
            // Double click or Return.
            if ids.count == 1, let id = ids.first { app.showOnMap(id) }
        }
        .alternatingRowBackgrounds(.disabled)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        #else
        // One song at a time on iPad: a tap selects it, with the row highlighted, and opens the inspector.
        Table(songs, selection: singleSelection, sortOrder: sortOrder) {
            columns
        }
        .contextMenu(forSelectionType: String.self) { ids in
            menu(ids)
        }
        .environment(\.defaultMinListRowHeight, rowHeight)
        // iPadOS fills the selected row with the tint: `surface3`, not gold (docs/design/m0-screens.md, Shell).
        .tint(Color.surface3)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        // The hard edge backs the pinned column header too, so rows don't show through it as they scroll.
        .scrollEdgeEffectStyle(.hard, for: .top)
        #endif
    }

    @TableColumnBuilder<Song, SongComparator>
    private var columns: some TableColumnContent<Song, SongComparator> {
        TableColumn(header(.title, .librarySortTitle), sortUsing: SongComparator(.title, order: .forward)) { song in
            titleCell(song)
        }
        .width(min: 180, ideal: 300)

        TableColumn(header(.bpm, .librarySortBpm), sortUsing: SongComparator(.bpm, order: .forward)) { song in
            BPMText(song.effectiveBPM)
                .cellText()
                .frame(maxWidth: .infinity, alignment: .trailing)
                .ownCellColors()
        }
        .tableWidth(ios: 64, mac: (48, 60, 80))
        .alignment(.trailing)

        TableColumn(header(.key, .librarySortKey), sortUsing: SongComparator(.key, order: .forward)) { song in
            KeyBadge(song.effectiveKey, size: keySize)
                .frame(maxWidth: .infinity, alignment: Self.keyAlignment)
                .ownCellColors()
        }
        .tableWidth(ios: 64, mac: (44, 56, 72))
        .alignment(Self.keyColumnAlignment)

        if showsEnergy {
            TableColumn(header(.energy, .librarySortEnergy), sortUsing: SongComparator(.energy, order: .forward)) { song in
                EnergyCell(value: song.effectiveEnergy)
                    .ownCellColors()
            }
            .tableWidth(ios: 120, mac: (72, 84, 110))
        }

        if showsLinks {
            TableColumn(header(.links, .librarySortLinks), sortUsing: SongComparator(.links, order: .forward)) { song in
                LinksCell(degree: library.graph.degree(of: song.id), alignment: Self.linksAlignment)
                    .ownCellColors()
            }
            .tableWidth(ios: 56, mac: (44, 52, 72))
            .alignment(Self.linksColumnAlignment)
        }

        if showsAdded {
            TableColumn(header(.dateAdded, .libraryColumnAdded), sortUsing: SongComparator(.dateAdded, order: .forward)) { song in
                Text(verbatim: Self.addedText(song.addedAt))
                    .monospacedDigit()
                    .cellText(.secondary)
                    .lineLimit(1)
                    .ownCellColors()
            }
            .tableWidth(ios: 80, mac: (60, 76, 110))
        }
    }

    // Key and Links are centred on iPad, where the table draws no column dividers; the Mac's dividers
    // already keep its headers apart.
    #if os(iOS)
    private static let keyAlignment: Alignment = .center
    private static let keyColumnAlignment: TableColumnAlignment = .center
    private static let linksAlignment: Alignment = .center
    private static let linksColumnAlignment: TableColumnAlignment = .center
    #else
    private static let keyAlignment: Alignment = .leading
    private static let keyColumnAlignment: TableColumnAlignment = .leading
    private static let linksAlignment: Alignment = .trailing
    private static let linksColumnAlignment: TableColumnAlignment = .trailing
    #endif

    @ViewBuilder
    private func menu(_ ids: Set<String>) -> some View {
        if ids.count == 1, let id = ids.first, let song = library.song(id) {
            SongMenuItems(song: song, app: app, player: player)
        }
    }

    private func titleCell(_ song: Song) -> some View {
        HStack(spacing: 10) {
            PreviewButton(song: song, style: .artwork, artSize: artSize)
                // Handed down directly: a table can rebuild its cells (the Mac does when the inspector
                // opens) where the scene's models aren't in the environment.
                .environment(player)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: song.display.title)
                    .font(.body)
                    .cellText()
                    .lineLimit(1)
                Text(verbatim: song.display.artists)
                    .font(.subheadline)
                    .cellText(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            #if os(iOS)
            // A compact table (iPad portrait with the inspector open) shows this column alone, so it
            // carries the key and BPM itself, in the iPhone row's columns.
            if sizeClass == .compact {
                KeyBadge(song.effectiveKey)
                    .frame(width: 40, alignment: .trailing)
                BPMText(song.effectiveBPM)
                    .font(.subheadline)
                    .cellText()
                    .frame(width: 48, alignment: .trailing)
            }
            #endif
        }
        #if os(iOS)
        // The selected row is `surface3` (the table's tint) under the row's own colours, never white text.
        .environment(\.backgroundProminence, .standard)
        // iPadOS pads every table row by about 11pt above and below; letting the two lines of names reach
        // into that padding keeps the row at 52pt.
        .frame(height: rowHeight - 10)
        .padding(.vertical, -6)
        #else
        .frame(minHeight: rowHeight - 8)
        #endif
    }

    /// A column's title: on iPad `ink2`, with the sorted column in gold. The Mac keeps its own header style.
    private func header(_ key: SongSort.Key, _ title: LocalizedStringResource) -> Text {
        #if os(iOS)
        Text(title).foregroundStyle(app.sort.key == key ? Color.goldText : Color.ink2)
        #else
        Text(title)
        #endif
    }

    /// The columns' comparators all run forward, so iPadOS draws the header's chevron the way the Mac does
    /// (it draws it against the column's own comparator, and showed "Added" newest first pointing up). A
    /// header picked fresh starts the way its key reads best, as the Sort menu does: newest, most links and
    /// highest energy first; a second click turns it round.
    private var sortOrder: Binding<[SongComparator]> {
        Binding(
            get: { [SongComparator(app.sort)] },
            set: { comparators in
                guard let first = comparators.first else { return }
                if first.key != app.sort.key {
                    app.sort = SongSort(key: first.key, ascending: first.key.field.ascendsByDefault)
                } else {
                    app.sort = first.sort
                }
            }
        )
    }

    /// `AppModel.selection` as one song or none.
    private var singleSelection: Binding<String?> {
        Binding(
            get: { app.selection.count == 1 ? app.selection.first : nil },
            set: { id in app.selection = id.map { [$0] } ?? [] }
        )
    }

    /// "Nov 15", with the year when it isn't this one.
    static func addedText(_ date: Date) -> String {
        let thisYear = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
        return thisYear
            ? date.formatted(.dateTime.month(.abbreviated).day())
            : date.formatted(.dateTime.month(.abbreviated).day().year())
    }
}

/// Text in a table cell. iPad: the label colour or `ink2`, also on a selected row's `surface3`, and the
/// label colour even in the later columns, which iPadOS would grey. Mac: primary or `ink2`, turning to
/// the system's white text on a selected row in the accent colour.
private struct CellText: ViewModifier {
    enum Level {
        case primary
        case secondary
    }

    let level: Level
    @Environment(\.backgroundProminence) private var prominence

    func body(content: Content) -> some View {
        #if os(macOS)
        switch (level, prominence) {
        case (.primary, _): content.foregroundStyle(.primary)
        case (.secondary, .increased): content.foregroundStyle(.secondary)
        case (.secondary, _): content.foregroundStyle(Color.ink2)
        }
        #else
        content.foregroundStyle(level == .primary ? Color.primary : Color.ink2)
        #endif
    }
}

private extension View {
    func cellText(_ level: CellText.Level = .primary) -> some View {
        modifier(CellText(level: level))
    }

    /// A selected iPad row keeps the cell's own colours on its `surface3` fill.
    func ownCellColors() -> some View {
        #if os(iOS)
        environment(\.backgroundProminence, .standard)
        #else
        self
        #endif
    }
}

/// Energy in a table cell: the number, then the meter.
private struct EnergyCell: View {
    let value: Int?

    var body: some View {
        HStack(spacing: 6) {
            Text(verbatim: value.map(String.init) ?? "?")
                .monospacedDigit()
                .cellText(value == nil ? .secondary : .primary)
                .frame(minWidth: 14, alignment: .trailing)
                .accessibilityHidden(true)
            EnergyMeter(value)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A song's transitions, in and out: the total, with "2 in, 1 out" as its tooltip.
private struct LinksCell: View {
    let degree: TransitionGraph.Degree
    let alignment: Alignment

    var body: some View {
        let total = degree.incoming + degree.outgoing
        Text(verbatim: total.formatted())
            .monospacedDigit()
            .cellText(total == 0 ? .secondary : .primary)
            .frame(maxWidth: .infinity, alignment: alignment)
            .help(Text(.libraryLinksDetail(degree.incoming, degree.outgoing)))
            .accessibilityLabel(Text(.libraryLinksSpoken(total)))
            .accessibilityValue(Text(.libraryLinksDetail(degree.incoming, degree.outgoing)))
    }
}

private extension TableColumn {
    /// A fixed width on iPad; on the Mac a range the user can drag within.
    func tableWidth(ios: CGFloat, mac: (min: CGFloat, ideal: CGFloat, max: CGFloat)) -> TableColumn<RowValue, Sort, Content, Label> {
        #if os(iOS)
        width(ios)
        #else
        width(min: mac.min, ideal: mac.ideal, max: mac.max)
        #endif
    }
}
