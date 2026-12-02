import StarhopCore
import StarhopStore
import SwiftUI

/// The Library on iPad and the Mac (docs/design/m0-screens.md, Library): a table with Title (the art,
/// which plays the preview, and the artists beneath), BPM, Key, Energy, Links and Added. Rows are 52pt on
/// iPad and 40 on the Mac. A header sorts by its column and keeps `AppModel.sort` in step with the Sort
/// menu. Selecting a song opens the inspector; on the Mac a double click or Return shows it on the map.
///
/// The table takes the keyboard whenever a song is selected (on the Mac also whenever the Library shows),
/// so Up and Down move the selection, and the inspector with it. The Mac's table moves it itself, with the
/// selected row in the accent colour; iPadOS's only moves a keyboard focus it never gets from a tap, so on
/// iPad the arrows move the selection here. (Before, a clicked or tapped row left the keyboard where it
/// was and the arrows did nothing: Mac gate, KEYS.md bug 1.)
///
/// At larger text sizes iPad's rows and fixed columns grow with the text and the names wrap, so nothing is
/// cut off; at accessibility sizes Energy and Links step aside for good, the rest step aside as the table
/// needs, by widths that grow with the text too, and when even BPM and Key don't fit beside a title they
/// go under the artist, as on iPhone. (Gate round 3: at AX5 the 52pt rows ran into each other.)
///
/// On iPad the table draws its own column header (`ColumnHeader`) above the rows rather than the
/// system's: each name lines up with its cells as measured, the sort chevron is gold like its name, and
/// the header is opaque night, so no row ever shows behind it or behind the toolbar above it. BPM, Key,
/// Links and Added have fixed widths (64, 64, 56, 80), Key and Links centred so no two names run together.
/// Title takes the room it needs up to 400pt (scaled), enough for the longest titles, and Energy takes
/// what's left past that, so the mixing facts (BPM, key, energy) sit by the title and the bookkeeping
/// (links, date added) at the far edge, rather than 300pt of nothing between a title and its tempo. (Given
/// two flexible columns iPadOS splits the room evenly, so Title's width is worked out here, from the
/// table's width less what its insets and gaps take, measured from the cells.) When the inspector leaves
/// too little room for six, Energy steps aside first, then Added, then Links, so the table never scrolls
/// sideways; the inspector shows them all. A compact table (portrait, beside the inspector) shows its
/// first column alone, so that column carries the key and BPM. The Mac keeps all six, its own header,
/// and lets the table's own column sizing handle a narrow window.
struct LibraryTable: View {
    let songs: [Song]
    /// While the Library fits a song: what the mix check says about each row's song after it, shown after
    /// the artist.
    var fitResults: [String: MixCheckResult] = [:]
    /// In the Couldn't Read list: why each row's music file wasn't read, after the artist in the title cell.
    var fileReasons: [String: LocalizedStringResource] = [:]

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(PreviewPlayer.self) private var player
    @Environment(FullTrackQueue.self) private var fileReading: FullTrackQueue?
    /// The table's width, which sets the columns it shows.
    @State private var width: CGFloat = 1000
    /// The widths below which Energy, then Added, then Links step aside, at the default text size.
    private let energyWidth: CGFloat = 700
    private let addedWidth: CGFloat = 570
    private let linksWidth: CGFloat = 480
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Each column's cells across the table, in global x, for the header to line up with. Title's is
    /// its names; `titleCellEdges` is the whole cell, art and all.
    @State private var columnEdges: [SongSort.Key: ClosedRange<CGFloat>] = [:]
    @State private var titleCellEdges: ClosedRange<CGFloat>?
    @State private var headerHeight: CGFloat = 0
    /// A compact table's key and BPM columns, as the iPhone row's.
    @ScaledMetric(relativeTo: .footnote) private var compactKeyColumn: CGFloat = 40
    @ScaledMetric(relativeTo: .subheadline) private var compactBPMColumn: CGFloat = 48
    #endif
    /// How wide Title grows on iPad before Energy takes the rest.
    @ScaledMetric(relativeTo: .body) private var titleMaxWidth: CGFloat = 400
    /// The body's size against the default, times 100: iPad's fixed widths grow with the text.
    @ScaledMetric(relativeTo: .body) private var typeScale: CGFloat = 100
    private var k: CGFloat { max(1, typeScale / 100) }
    /// The names wrap at larger sizes, so Title's least width stays as it is.
    private let titleMinWidth: CGFloat = 180
    private var energyMinWidth: CGFloat { 120 * k }
    /// iPad's fixed columns at the default text size (the Mac's are ranges of its own).
    private static let fixedWidths: (bpm: CGFloat, key: CGFloat, links: CGFloat, added: CGFloat) = (64, 64, 56, 80)

    /// The table has the keyboard, so Up and Down move the selection (and on the Mac, Return shows the song
    /// on the map).
    @FocusState private var hasKeyboard: Bool

    #if os(macOS)
    private let artSize: CGFloat = 24
    private let rowHeight: CGFloat = 40
    private let keySize: KeyBadge.Size = .small
    /// The Mac table's own column header, which the drop overlay's dashed rect starts below.
    private let headerHeight: CGFloat = 28
    #else
    /// 32pt at the default text size, growing with the names beside it to 64 at the largest sizes, where
    /// a 32pt cover sat small beside 60pt titles (gate round 3).
    @ScaledMetric(relativeTo: .body) private var scaledArtSize: CGFloat = 32
    private var artSize: CGFloat { min(scaledArtSize, 64) }
    /// 52pt at the default text size, growing with it.
    @ScaledMetric(relativeTo: .body) private var rowHeight: CGFloat = 52
    private let keySize: KeyBadge.Size = .regular
    /// Past the default text size, rows grow and names wrap.
    private var growsWithText: Bool { dynamicTypeSize > .large }
    #endif

    /// The title cell's reason and fit under the artist, not beside it: iPad at accessibility sizes.
    private var marksBelow: Bool {
        #if os(iOS)
        dynamicTypeSize.isAccessibilitySize
        #else
        false
        #endif
    }

    private var showsEnergy: Bool {
        #if os(iOS)
        !dynamicTypeSize.isAccessibilitySize && width >= energyWidth * k
        #else
        width >= energyWidth
        #endif
    }

    private var showsAdded: Bool {
        #if os(iOS)
        width >= addedWidth * k
        #else
        width >= addedWidth
        #endif
    }

    private var showsLinks: Bool {
        #if os(iOS)
        !dynamicTypeSize.isAccessibilitySize && width >= linksWidth * k
        #else
        width >= linksWidth
        #endif
    }

    /// BPM and Key as columns of their own; at accessibility sizes, only while they fit beside a title.
    private var showsStatColumns: Bool {
        #if os(iOS)
        !dynamicTypeSize.isAccessibilitySize || width >= titleMinWidth + (Self.fixedWidths.bpm + Self.fixedWidths.key) * k + 80
        #else
        true
        #endif
    }

    /// The title cell carries the key and BPM itself: a compact table shows that column alone, and at
    /// accessibility sizes a narrow one has no room for their columns.
    private var statsInTitle: Bool {
        #if os(iOS)
        sizeClass == .compact || !showsStatColumns
        #else
        false
        #endif
    }

    /// iPad draws the header itself, except on a compact table, which shows its first column alone and
    /// no header.
    private var showsOwnHeader: Bool {
        #if os(iOS)
        sizeClass != .compact
        #else
        false
        #endif
    }

    var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                #if os(iOS)
                if showsOwnHeader {
                    ColumnHeader(columns: headerColumns, edges: columnEdges)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                }
                #endif
                // The Mac drops columns by width too, as iPad does: beside the inspector in a small window
                // the Key column was cut through its badges, with the rest off to the side.
                table
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            }
            .preference(key: DropOverlay.TopInsetKey.self, value: dropTopInset)
            #if os(macOS)
            .onAppear { hasKeyboard = true }
            #endif
            // Selecting a song gives the table the keyboard and opens the inspector; one selected from
            // elsewhere (a transition in the inspector, Show Song) scrolls into view.
            .onChange(of: app.selection) { _, selection in
                if !selection.isEmpty { hasKeyboard = true }
                guard selection.count == 1, let id = selection.first else { return }
                app.isInspectorPresented = true
                withAnimation(Motion.standard.current) { proxy.scrollTo(id) }
            }
            .task {
                guard app.selection.count == 1, let id = app.selection.first else { return }
                try? await Task.sleep(for: .milliseconds(300))
                proxy.scrollTo(id, anchor: .center)
            }
            #if os(iOS)
            // Folded and opened out again (an iPhone Duo): the table starts where the list was, unless a
            // song is selected, which the table shows instead.
            .task(id: app.libraryScrollTarget) {
                guard let target = app.libraryScrollTarget else { return }
                guard app.selection.isEmpty else { app.libraryScrollTarget = nil; return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                app.libraryScrollTarget = nil
                guard let id = songs.first(where: { target.contains($0.id) })?.id else { return }
                proxy.scrollTo(id, anchor: .top)
            }
            #endif
        }
    }

    /// The drop overlay's dashed rect starts below the column header.
    private var dropTopInset: CGFloat {
        #if os(iOS)
        showsOwnHeader ? headerHeight : 0
        #else
        headerHeight
        #endif
    }

    @ViewBuilder
    private var table: some View {
        @Bindable var app = app
        #if os(macOS)
        Table(of: Song.self, selection: $app.selection, sortOrder: sortOrder) {
            columns
        } rows: {
            draggableRows
        }
        .contextMenu(forSelectionType: String.self) { ids in
            menu(ids)
        } primaryAction: { ids in
            // Double click or Return.
            if ids.count == 1, let id = ids.first { app.showOnMap(id) }
        }
        // A click selects a row through the row's own cells, which leaves the keyboard where it was (the
        // window, or the search field), so the arrow keys went nowhere (Mac gate, KEYS.md bug 1). The
        // table takes it whenever the Library shows and whenever a song is selected.
        .focused($hasKeyboard)
        // With the table focused, AppKit's table takes Space for its type-to-select before the Song menu's
        // Play Preview (Space) sees it, so Space did nothing (Mac hand check, 2026-11-16). The table plays
        // it here, as the menu would.
        .onKeyPress(.space) { playSelection() }
        // Likewise N (Add Next…) and ⇧N (Add Before…) on the selected song: the table keeps plain letters for
        // its type-to-select, so the Song menu's shortcuts never saw them while the table had the keyboard.
        .onKeyPress(characters: CharacterSet(charactersIn: "nN"), phases: .down) { press in
            addAroundSelection(press)
        }
        .alternatingRowBackgrounds(.disabled)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        #else
        // One song at a time on iPad: a tap selects it, with the row highlighted, and opens the inspector.
        iosTable
        .tableColumnHeaders(.hidden)
        .contextMenu(forSelectionType: String.self) { ids in
            menu(ids)
        }
        // A tap selects a row without giving the table the keyboard, and the table by itself never took it,
        // so the arrows did nothing. Focusable, it takes it on a selection (with no halo: the selected row
        // already says where you are), and Down and Up move the selection.
        .focusable()
        .focused($hasKeyboard)
        .focusEffectDisabled()
        .onKeyPress(.downArrow) { moveSelection(by: 1) }
        .onKeyPress(.upArrow) { moveSelection(by: -1) }
        .environment(\.defaultMinListRowHeight, rowHeight)
        // iPadOS fills the selected row with the tint: `surface3`, not gold (docs/design/m0-screens.md, Shell).
        // The system header drew its sort chevron in the tint too, nearly invisible, hence ColumnHeader.
        .tint(Color.surface3)
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
        #endif
    }

    /// On iPad and the Mac each row can be picked up and dropped on a set, in the sidebar or on its page
    /// (SongDrag); on the Mac a row that's part of the selection carries the whole selection.
    private var draggableRows: some TableRowContent<Song> {
        ForEach(songs) { song in
            TableRow(song)
                .draggable(SongDrag(songID: song.id))
        }
    }

    #if os(iOS)
    /// The iPhone's one-column table has no sidebar to drop on, and stays the plain table it was: with rows
    /// of its own it gave the accessibility audit clipped texts it couldn't name (FileStatesTests,
    /// 2026-11-25).
    @ViewBuilder
    private var iosTable: some View {
        if isCompactTable {
            Table(songs, selection: singleSelection, sortOrder: sortOrder) {
                columns
            }
        } else {
            Table(of: Song.self, selection: singleSelection, sortOrder: sortOrder) {
                columns
            } rows: {
                draggableRows
            }
        }
    }
    #endif

    private var isCompactTable: Bool {
        #if os(iOS)
        sizeClass == .compact
        #else
        false
        #endif
    }

    @TableColumnBuilder<Song, SongComparator>
    private var columns: some TableColumnContent<Song, SongComparator> {
        TableColumn(header(.title, .librarySortTitle), sortUsing: SongComparator(.title, order: .forward)) { song in
            titleCell(song)
        }
        .titleWidth(fixed: titleWidth, min: titleMinWidth)

        if showsStatColumns {
            TableColumn(header(.bpm, .librarySortBpm), sortUsing: SongComparator(.bpm, order: .forward)) { song in
                BPMText(song.effectiveBPM, style: .row)
                    .cellText()
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .ownCellColors()
                    .columnProbe(.bpm, report: reportEdges)
            }
            .tableWidth(ios: Self.fixedWidths.bpm * k, mac: (48, 60, 80))
            .alignment(.trailing)

            TableColumn(header(.key, .librarySortKey), sortUsing: SongComparator(.key, order: .forward)) { song in
                KeyBadge(song.effectiveKey, size: keySize, songID: song.id)
                    .frame(maxWidth: .infinity, alignment: Self.keyAlignment)
                    .ownCellColors()
                    .columnProbe(.key, report: reportEdges)
            }
            .tableWidth(ios: Self.fixedWidths.key * k, mac: (44, 56, 72))
            .alignment(Self.keyColumnAlignment)
        }

        if showsEnergy {
            TableColumn(header(.energy, .librarySortEnergy), sortUsing: SongComparator(.energy, order: .forward)) { song in
                EnergyCell(value: song.effectiveEnergy)
                    .ownCellColors()
                    .columnProbe(.energy, report: reportEdges)
            }
            .energyWidth(min: energyMinWidth)
        }

        if showsLinks {
            TableColumn(header(.links, .librarySortLinks), sortUsing: SongComparator(.links, order: .forward)) { song in
                LinksCell(degree: library.graph.degree(of: song.id), alignment: Self.linksAlignment)
                    .ownCellColors()
                    .columnProbe(.links, report: reportEdges)
            }
            .tableWidth(ios: Self.fixedWidths.links * k, mac: (44, 52, 72))
            .alignment(Self.linksColumnAlignment)
        }

        if showsAdded {
            TableColumn(header(.dateAdded, .libraryColumnAdded), sortUsing: SongComparator(.dateAdded, order: .forward)) { song in
                Text(verbatim: Self.addedText(song.addedAt))
                    .monospacedDigit()
                    .cellText(.secondary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .ownCellColors()
                    .columnProbe(.dateAdded, report: reportEdges)
            }
            .tableWidth(ios: Self.fixedWidths.added * k, mac: (100, 104, 120))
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

    #if os(iOS)
    /// iPad's header, in the table's column order, with each name aligned as its cells are.
    private var headerColumns: [ColumnHeader.Column] {
        var columns: [ColumnHeader.Column] = [.init(key: .title, title: .librarySortTitle, alignment: .leading)]
        if showsStatColumns {
            columns.append(.init(key: .bpm, title: .librarySortBpm, alignment: .trailing))
            columns.append(.init(key: .key, title: .librarySortKey, alignment: .center))
        }
        if showsEnergy { columns.append(.init(key: .energy, title: .librarySortEnergy, alignment: .leading)) }
        if showsLinks { columns.append(.init(key: .links, title: .librarySortLinks, alignment: .center)) }
        if showsAdded { columns.append(.init(key: .dateAdded, title: .libraryColumnAdded, alignment: .leading)) }
        return columns
    }
    #endif

    /// A cell reporting where its column runs. Every row reports the same edges, so only a change is kept.
    private func reportEdges(_ key: SongSort.Key, _ edges: ClosedRange<CGFloat>) {
        #if os(iOS)
        if columnEdges[key] != edges { columnEdges[key] = edges }
        #endif
    }

    private func reportTitleCell(_ key: SongSort.Key, _ edges: ClosedRange<CGFloat>) {
        #if os(iOS)
        if titleCellEdges != edges { titleCellEdges = edges }
        #endif
    }

    /// Title's width on iPad while Energy shows: what it needs up to `titleMaxWidth`, leaving Energy at
    /// least `energyMinWidth`. The room is the table's width less its insets and the gaps between
    /// columns, which is the width less what the shown columns' cells measure. Nil (Title flexible)
    /// until every shown column has been measured, and whenever Energy has stepped aside.
    private var titleWidth: CGFloat? {
        #if os(iOS)
        guard showsEnergy, let title = titleCellEdges else { return nil }
        var keys: [SongSort.Key] = [.bpm, .key, .energy]
        if showsLinks { keys.append(.links) }
        if showsAdded { keys.append(.dateAdded) }
        var measured = title.upperBound - title.lowerBound
        var fixed: CGFloat = 0
        for key in keys {
            guard let edges = columnEdges[key] else { return nil }
            let cell = edges.upperBound - edges.lowerBound
            measured += cell
            if key != .energy { fixed += cell }
        }
        // Whole points, with one to spare, so a cell's sub-point rounding never moves Title back and forth.
        let overhead = max(0, width - measured).rounded(.up) + 1
        let room = width - overhead - fixed - energyMinWidth
        return min(titleMaxWidth, max(titleMinWidth, room)).rounded(.down)
        #else
        nil
        #endif
    }

    #if os(macOS)
    /// Space on the focused table: plays or pauses the selected song, else the one in the player bar, as
    /// Song > Play Preview does.
    private func playSelection() -> KeyPress.Result {
        if app.selection.count == 1, let id = app.selection.first, let song = library.song(id), player.canPlay(song) {
            player.toggle(song)
            return .handled
        }
        guard player.isLoaded else { return .ignored }
        player.toggleCurrent()
        return .handled
    }

    /// N and ⇧N on the focused table: the Song Picker after or before the selected song, as the Song menu's
    /// Add Next… and Add Before… do. ⌘N, ⌥N and ⌃N stay the menus'; with no song selected, or a picker
    /// already open, the key goes on.
    private func addAroundSelection(_ press: KeyPress) -> KeyPress.Result {
        guard press.modifiers.isDisjoint(with: [.command, .option, .control]),
              app.selection.count == 1, let id = app.selection.first, library.song(id) != nil,
              app.pickerIntent == nil, !app.isEditingText
        else { return .ignored }
        app.requestPicker(press.modifiers.contains(.shift) ? .before(to: id) : .next(from: id))
        return .handled
    }
    #endif

    @ViewBuilder
    private func menu(_ ids: Set<String>) -> some View {
        if ids.count == 1, let id = ids.first, let song = library.song(id) {
            SongMenuItems(
                song: song, app: app, player: player, library: library, actions: actions, files: fileReading,
                fileActionFirst: fileReasons[id] != nil
            )
        } else if ids.count == 2 {
            // Two songs selected: the path between them, in the order they sit in the table.
            let ordered = songs.map(\.id).filter { ids.contains($0) }
            Button {
                app.findPath(from: ordered.first, to: ordered.last)
            } label: {
                Label { Text(.commandFindPathBetween) } icon: {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                }
            }
        }
    }

    @ViewBuilder
    private func titleCell(_ song: Song) -> some View {
        let cell = HStack(spacing: 10) {
            PreviewButton(song: song, style: .artwork, artSize: artSize, isListRow: true)
                // Handed down directly: a table can rebuild its cells (the Mac does when the inspector
                // opens) where the scene's models aren't in the environment.
                .environment(player)
                #if os(iOS)
                .accessibilityHidden(true, isEnabled: LibraryPreviewAction.usesRowAction)
                #endif
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: song.display.title)
                    .font(.body)
                    .cellText()
                    .lineLimit(nameLines)
                // At accessibility sizes (iPad) the reason and the fit go on their own line under the artist, as
                // the phone's row has them, so a name never breaks inside a word (desk/2026-11-28-app-audit.md, G).
                (marksBelow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))) {
                    Text(verbatim: song.display.artists)
                        .font(.subheadline)
                        .cellText(.secondary)
                        .lineLimit(nameLines)
                    if let reason = fileReasons[song.id] {
                        LibraryFileReason(reason: reason, leadingDot: !marksBelow)
                            .cellText(.secondary)
                            .layoutPriority(1)
                    }
                    if let fit = fitResults[song.id] {
                        LibraryFitMark(result: fit)
                            .layoutPriority(1)
                    }
                }
                #if os(iOS)
                // At accessibility sizes the title cell's key and BPM go under the artist, as on iPhone.
                if statsInTitle && dynamicTypeSize.isAccessibilitySize {
                    HStack(spacing: 8) {
                        compactStats(song)
                    }
                    .padding(.top, 4)
                }
                #endif
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // "Title" sits over the names, not the art, as the rows' separators do.
            .columnProbe(.title, report: reportEdges)
            #if os(iOS)
            // A compact table (iPad portrait with the inspector open) shows this column alone, so it
            // carries the key and BPM itself, in the iPhone row's columns.
            if statsInTitle && !dynamicTypeSize.isAccessibilitySize {
                compactStats(song)
            }
            #endif
        }
        .columnProbe(.title, report: reportTitleCell)
        #if os(iOS)
        // The selected row is `surface3` (the table's tint) under the row's own colours, never white text.
        .environment(\.backgroundProminence, .standard)
        // iPadOS pads every table row by about 11pt above and below; letting the two lines of names reach
        // into that padding keeps the row at 52pt. Past the default text size the row grows with its names.
        .frame(minHeight: rowHeight - 10, maxHeight: growsWithText ? nil : rowHeight - 10)
        .padding(.vertical, -6)
        // Where the table is, for the iPhone's list to open at when the window folds (an iPhone Duo).
        .onScrollVisibilityChange(threshold: 0.5) { shown in
            app.libraryRow(song.id, isShown: shown, compact: false)
        }
        // A row scrolled far off gives its cell to another without saying it went.
        .onDisappear { app.libraryRow(song.id, isShown: false, compact: false) }
        #else
        .frame(minHeight: rowHeight - 8)
        #endif

        #if os(iOS)
        if LibraryPreviewAction.usesRowAction {
            // One element that reads title first, still a button: a tap on the row opens the song.
            cell
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityInputLabels([Text(verbatim: song.display.title)])
                .accessibilityActions { LibraryPreviewAction(song: song, player: player) }
        } else {
            cell
        }
        #else
        cell
        #endif
    }

    #if os(iOS)
    /// A compact table's key and BPM, in the iPhone row's columns (growing with the text).
    @ViewBuilder
    private func compactStats(_ song: Song) -> some View {
        KeyBadge(song.effectiveKey, songID: song.id)
            .frame(width: compactKeyColumn, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
        BPMText(song.effectiveBPM, style: .row)
            .cellText()
            .frame(width: compactBPMColumn, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
    }
    #endif

    /// Names on one line at the default text size; past it, they wrap.
    private var nameLines: Int? {
        #if os(iOS)
        growsWithText ? nil : 1
        #else
        1
        #endif
    }

    /// A column's title for the Mac's own header. (iPad hides the table's header and draws ColumnHeader.)
    private func header(_ key: SongSort.Key, _ title: LocalizedStringResource) -> Text {
        Text(title)
    }

    /// The columns' comparators all run forward, so the Mac draws the header's chevron the right way round
    /// (against the column's own comparator, a reverse one showed "Added" newest first pointing up). A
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

    #if os(iOS)
    /// Down and Up on iPad: the next or the previous song, or the first when none is selected.
    private func moveSelection(by step: Int) -> KeyPress.Result {
        guard app.selection.count == 1, let id = app.selection.first,
              let index = songs.firstIndex(where: { $0.id == id }) else {
            guard step > 0, let first = songs.first else { return .ignored }
            app.selection = [first.id]
            return .handled
        }
        let next = index + step
        if songs.indices.contains(next) { app.selection = [songs[next].id] }
        return .handled
    }
    #endif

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

#if os(iOS)
/// iPad's column header: the names over their cells, `ink2`, and the sorted one in gold with a gold chevron
/// after it (up for ascending, down for descending). A name sits where its cells sit, measured from the
/// rows: Title over the names (not the art), BPM flush with the numbers' trailing edge, Key and Links
/// centred, Energy and Added at their leading edge; a chevron hangs past the name so it never pushes it
/// out of line. Under a centred name the name and its chevron are centred together, so the chevron after
/// "Key" keeps clear of "Energy" (gate round 3: they nearly touched). Tapping a name sorts by it, the way its key reads best first, and tapping it again turns it
/// round, as the Sort menu does. Opaque night with a hairline under it, so rows pass under it cleanly.
private struct ColumnHeader: View {
    struct Column: Identifiable {
        let key: SongSort.Key
        let title: LocalizedStringResource
        let alignment: Alignment

        var id: SongSort.Key { key }
    }

    let columns: [Column]
    let edges: [SongSort.Key: ClosedRange<CGFloat>]

    @Environment(AppModel.self) private var app
    @State private var originX: CGFloat = 0
    /// The chevron and its gap, which a centred name makes room for.
    @ScaledMetric(relativeTo: .caption) private var chevronRoom: CGFloat = 15

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(columns) { column in
                if let range = edges[column.key] {
                    name(column)
                        .frame(width: max(0, range.upperBound - range.lowerBound))
                        .offset(x: range.lowerBound - originX)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minX } action: { originX = $0 }
        .overlay(alignment: .bottomLeading) {
            if let start = edges[.title]?.lowerBound,
               let end = columns.compactMap({ edges[$0.key]?.upperBound }).max(), end > start {
                Rectangle()
                    .fill(Color.hairline)
                    .frame(width: end - start, height: 1)
                    .offset(x: start - originX)
            }
        }
        .background(Color.nightNavy)
    }

    private func name(_ column: Column) -> some View {
        let isSorted = app.sort.key == column.key
        return Button {
            sort(by: column.key)
        } label: {
            Text(column.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSorted ? Color.goldText : Color.ink2)
                .lineLimit(1)
                .fixedSize()
                .overlay(alignment: .trailing) {
                    if isSorted {
                        // A zero-wide frame at the name's trailing edge, the chevron spilling out of it.
                        Image(systemName: app.sort.ascending ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.goldText)
                            .contentTransition(.symbolEffect(.replace))
                            .fixedSize()
                            .padding(.leading, 5)
                            .frame(width: 0, alignment: .leading)
                    }
                }
                .padding(.trailing, isSorted && column.alignment == .center ? chevronRoom : 0)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: column.alignment)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(Text(column.title))
        .accessibilityValue(isSorted ? Text(column.key.orderTitle(ascending: app.sort.ascending)) : Text(verbatim: ""))
        .accessibilityAddTraits(isSorted ? [.isHeader, .isSelected] : .isHeader)
    }

    private func sort(by key: SongSort.Key) {
        if app.sort.key == key {
            app.sort.ascending.toggle()
        } else {
            app.sort = SongSort(key: key, ascending: key.field.ascendsByDefault)
        }
    }
}
#endif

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

    /// iPad: reports where this cell runs across the table (global x), for the column header.
    func columnProbe(_ key: SongSort.Key, report: @escaping (SongSort.Key, ClosedRange<CGFloat>) -> Void) -> some View {
        #if os(iOS)
        onGeometryChange(for: ClosedRange<CGFloat>.self) { proxy in
            let frame = proxy.frame(in: .global)
            return frame.minX...max(frame.minX, frame.maxX)
        } action: { edges in
            report(key, edges)
        }
        #else
        self
        #endif
    }
}

/// Energy in a table cell: the number, then the meter. On iPad the number's box is one digit wide, right
/// aligned, so a single digit starts at the cell's leading edge (where the header's "Energy" starts) and a
/// 10 hangs a digit to the left, keeping every meter in line. The Mac's box fits two.
private struct EnergyCell: View {
    let value: Int?

    #if os(iOS)
    /// One body-size digit: SF Pro's tabular figures are 0.605em, 10.28pt at 17.
    @ScaledMetric(relativeTo: .body) private var digitWidth: CGFloat = 10.28
    #endif

    var body: some View {
        HStack(spacing: 6) {
            // No energy yet is blank beside the empty meter, as a missing BPM is (never a "?").
            Text(verbatim: value.map(String.init) ?? BPMText.blank)
                .monospacedDigit()
                .cellText(.primary)
                #if os(iOS)
                .fixedSize()
                .frame(width: digitWidth, alignment: .trailing)
                #else
                .frame(minWidth: 14, alignment: .trailing)
                #endif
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

    /// Title: on iPad the width worked out for it, once there is one, else all the room the fixed columns
    /// leave; the Mac's grows freely.
    func titleWidth(fixed: CGFloat?, min: CGFloat) -> TableColumn<RowValue, Sort, Content, Label> {
        #if os(iOS)
        if let fixed {
            width(fixed)
        } else {
            width(min: min, ideal: 300)
        }
        #else
        width(min: min, ideal: 300)
        #endif
    }

    /// Energy: on iPad `min` at least, and whatever Title leaves; on the Mac a range.
    func energyWidth(min: CGFloat) -> TableColumn<RowValue, Sort, Content, Label> {
        #if os(iOS)
        width(min: min, ideal: min)
        #else
        width(min: 72, ideal: 84, max: 110)
        #endif
    }
}
