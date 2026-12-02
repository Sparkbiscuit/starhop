import StarhopCore
import SwiftUI

/// iPad and the Mac (docs/design/m0-screens.md, Shell): a split view with the sections in the sidebar
/// (`AppSection.sidebar`; Library, Sets and Ideas with their counts), the section in the detail, the player
/// as a glass capsule along the detail's bottom, and a song or a transition in the inspector, which never
/// opens at launch. The detail's stack holds a set's page while Sets shows (`AppModel.setsPath`).
struct RegularRoot: View {
    /// Where a dropped file lands: the detail column below the toolbar (on the Library, from its column
    /// header's rule), in global coordinates. RootView draws the drop overlay over the whole window with it.
    @Binding var dropTarget: CGRect?

    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library
    @Environment(PreviewPlayer.self) private var player
    @Environment(CatalogBackfillQueue.self) private var backfill
    @Environment(PreviewAnalysisQueue.self) private var analysis
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(LibraryActions.self) private var actions
    @State private var detailFrame: CGRect = .zero
    /// The set in the sidebar that songs are being dragged over.
    @State private var dropSetID: String?
    @State private var dropTopInset: CGFloat = 0
    @State private var columns: NavigationSplitViewVisibility = Self.launchColumns
    @State private var isPortrait = false
    /// The app, not the person, is putting the upright sidebar away (a place picked, the inspector opening),
    /// so the change isn't saved as their choice.
    @State private var isHidingForTheMap = false
    /// The launch is bringing the upright sidebar in (`.task`), not the person.
    @State private var isOpeningAtLaunch = false
    #if os(iOS)
    /// The sidebar as the person last left it, "shown" or "hidden", for the next launch; empty until they
    /// first show or hide it.
    @AppStorage(Self.sidebarKey) private var savedSidebar = ""
    #endif

    /// Where the iPad keeps the sidebar's last visibility (`-StarhopReset` clears it).
    static let sidebarKey = "sidebarVisibility"

    /// The sidebar at launch. On iPad, as it was last left, and showing until it's first hidden, so on an
    /// iPad held upright the places are the first thing you see (usability-2, 1); `.automatic` hid it
    /// upright, with nothing on the screen saying where the other places were. The Mac's window keeps its
    /// own.
    private static var launchColumns: NavigationSplitViewVisibility {
        #if os(iOS)
        UserDefaults.standard.string(forKey: sidebarKey) == "hidden" ? .detailOnly : .all
        #else
        .automatic
        #endif
    }

    /// The open set's row draws surface2; a row songs are dragged over draws surface3 with a gold edge.
    @ViewBuilder
    private func sidebarSetBackground(_ setID: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        if dropSetID == setID {
            shape.fill(Color.surface3).overlay(shape.strokeBorder(Color.starGold, lineWidth: 1.5))
        } else if app.currentSetID == setID {
            shape.fill(Color.surface2)
        }
    }

    var body: some View {
        @Bindable var app = app
        NavigationSplitView(columnVisibility: $columns) {
            List(selection: sidebarSelection) {
                ForEach(AppSection.places) { section in
                    SidebarRow(section: section, count: sidebarCount(for: section))
                        .tag(SidebarItem.section(section))
                }
                // Sets, the way Music lists playlists (docs/design/navigation.md, The sidebar): All Sets, then
                // each set and chain by name, most recently edited first.
                Section {
                    // All Sets draws its own highlight too, so the sidebar has one selection: All Sets on the
                    // Sets page, the open set's row on its page, never both (Mac addendum b).
                    Button {
                        app.setsPath.removeAll()
                        app.section = .sets
                    } label: {
                        // Gold like the places' glyphs: a plain button would draw it in the Mac's accent blue.
                        Label { Text(.navSetsAll) } icon: { Image(systemName: "square.grid.2x2").foregroundStyle(Color.goldText) }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(
                        app.section == .sets && app.currentSetID == nil
                            ? RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.surface2)
                            : nil
                    )
                    .accessibilityAddTraits(app.section == .sets && app.currentSetID == nil ? .isSelected : [])
                    // Buttons, not selectable rows: a change of the sidebar's selection resets the detail
                    // column's stack in a split view, so selecting a set's row as its page opened popped the
                    // page straight off again (iPad EditingTests). The open set's row draws its own highlight.
                    ForEach(sidebarSets) { setlist in
                        Button {
                            if app.currentSetID != setlist.id { app.showSet(setlist.id) }
                        } label: {
                            SidebarSetRow(setlist: setlist)
                        }
                        .buttonStyle(.plain)
                        // Songs dragged from the Library go on the end of the set (SongDrag); the row
                        // lights while they're over it.
                        .dropDestination(for: SongDrag.self) { items, _ in
                            let songIDs = items.map(\.songID).filter { library.song($0) != nil }
                            guard !songIDs.isEmpty else { return false }
                            actions.addSongs(songIDs, toSet: setlist.id)
                            return true
                        } isTargeted: { targeted in
                            withAnimation(Motion.standard.current) {
                                if targeted {
                                    dropSetID = setlist.id
                                } else if dropSetID == setlist.id {
                                    dropSetID = nil
                                }
                            }
                        }
                        .listRowBackground(sidebarSetBackground(setlist.id))
                    }
                } header: {
                    SidebarSetsHeader()
                }
                #if os(iOS)
                // At accessibility sizes sync's status and About Starhop are the list's last rows, scrolling
                // with the rest: pinned to the foot they took most of the sidebar's height and the places
                // went under them (the app audit, 2026-11-28).
                if dynamicTypeSize.isAccessibilitySize {
                    Section {
                        SyncStatusFooter(alignment: .leading)
                            .padding(.vertical, 6)
                            .listRowBackground(Color.clear)
                        AboutSidebarButton()
                            .listRowBackground(Color.clear)
                    }
                }
                #endif
            }
            // 280 so set names stay whole ("Longest chain", desk 2026-11-17-whole-app, item 10); at
            // accessibility sizes wider again, so "Star Map" and "Library" stay whole words.
            .navigationSplitViewColumnWidth(
                min: 240, ideal: dynamicTypeSize.isAccessibilitySize ? 320 : 280,
                max: dynamicTypeSize.isAccessibilitySize ? 360 : 320
            )
            #if os(macOS)
            // One night across the window (art gap 2, navigation.md): the sidebar on navy, not the system's
            // flat grey panel beside the sky.
            .scrollContentBackground(.hidden)
            .background(Color.nightNavy)
            .modifier(TouchSidebarRows())
            #else
            // iPadOS's sidebar glass reads as a neutral grey beside the night; surface1 under it keeps the
            // temperature across the split (desk 2026-11-17-whole-app, item 10).
            .scrollContentBackground(.hidden)
            .background(Color.surface1)
            #endif
            #if os(iOS)
            .navigationTitle(Text(.appName))
            // The wordmark in the title's place (StarhopWordmark), through the bar's own title placement, at the
            // inline title's 12 pt of cap. iPadOS's sidebar shows only the inline title, never a large one. The
            // navigation title stays beneath it, for VoiceOver and the window's name.
            .toolbar {
                ToolbarItem(placement: .title) {
                    StarhopWordmark(cap: 12)
                }
            }
            // The selected row's label: goldText was 4.0:1 on iPadOS's light selection.
            .tint(.sidebarGold)
            // iCloud sync's quiet status at the foot of the sidebar, as Mail keeps its own (App/Sync). The
            // Mac's is in Settings. Its glyph lines up with the places' glyphs above. A bar, not a plain inset:
            // a sidebar with more sets than fit scrolled its rows under the words with nothing between them;
            // the bar's scroll edge effect keeps them from showing through. At accessibility sizes it's the
            // list's last rows instead (above).
            .safeAreaBar(edge: .bottom) {
                if !dynamicTypeSize.isAccessibilitySize {
                    SyncStatusFooter(alignment: .leading)
                        .padding(.leading, 31)
                        .padding(.trailing, 20)
                        .padding(.vertical, 10)
                }
            }
            // About Starhop, below it (App/About).
            .modifier(AboutSidebarFoot(isPinned: !dynamicTypeSize.isAccessibilitySize))
            #endif
        } detail: {
            NavigationStack(path: detailPath) {
                SectionContent(section: app.section)
                    .modifier(RootSidebarButton(columns: $columns))
                    .navigationDestination(for: AppRoute.self) { route in
                        RouteDestination(route: route)
                            .modifier(PlayerCapsuleInset())
                            .modifier(PushedPageInspector())
                    }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if player.isLoaded {
                            NowPlayingBar(style: .capsule)
                                .padding(.horizontal, 20)
                                .padding(.bottom, 12)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .animation(Motion.standard, value: player.isLoaded)
                    // The column inside its toolbar, for the drop overlay's dashed rect.
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                        detailFrame = frame
                        updateDropTarget()
                    }
                    .onPreferenceChange(DropOverlay.TopInsetKey.self) { inset in
                        dropTopInset = inset
                        updateDropTarget()
                    }
            }
            // On the stack, not inside it: inside, iPadOS keeps the screens' titles, search fields and
            // toolbar items out of the navigation bar.
            .inspector(isPresented: app.inspectorShown) {
                RegularInspector()
                    .inspectorColumnWidth(min: 320, ideal: 360, max: 440)
            }
        }
        #if os(iOS)
        // Upright (or in a narrow window) the sidebar slides over the map, as Mail and Notes do, and side by
        // side in landscape: `.automatic` does both. `.balanced` had left the map about 500pt upright, its
        // title cut to "S" and One Song's Add Before off the screen (usability-2 gate, 1). One style, so a
        // rotation never rebuilds the split view and the map keeps its state.
        .navigationSplitViewStyle(.automatic)
        #else
        .navigationSplitViewStyle(.balanced)
        #endif
        #if os(iOS)
        // iPad portrait: the inspector opening beside the sidebar laid itself over the table and dimmed it.
        // Put the sidebar away while it's open, as Music and Files do, so the table keeps its width (desk
        // 2026-11-17-whole-app, item 11).
        .onGeometryChange(for: Bool.self) { $0.size.height > $0.size.width } action: { isPortrait = $0 }
        // Upright, `.automatic` starts with the sidebar away whatever `columns` says, so the first launch (or
        // one after it was left showing) brings it in just after, over the map (usability-2, 1, and its gate).
        .task {
            // Only as the window opens: a split view made again because the window grew (an iPhone Duo
            // opened out, an iPad split widened) keeps what you were looking at in front, and its own first
            // layout isn't saved as the person's choice.
            if app.hasChangedLayout {
                isOpeningAtLaunch = true
                try? await Task.sleep(for: .milliseconds(600))
                isOpeningAtLaunch = false
                return
            }
            guard savedSidebar != "hidden" else { return }
            isOpeningAtLaunch = true
            defer { isOpeningAtLaunch = false }
            // The window may come up in landscape and turn upright a moment later: watch for 3 seconds.
            for _ in 0..<30 where !isPortrait {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard isPortrait else { return }
            // The split view settles its first layout after this and can put the sidebar away again: look
            // twice more and bring it back if it went.
            var isFirst = true
            for _ in 0..<3 {
                try? await Task.sleep(for: .milliseconds(400))
                // A song opened in the inspector by now (a link, Spotlight) keeps the map's width: the
                // sidebar beside both left the map a sliver.
                if app.inspectorShown.wrappedValue { break }
                guard isFirst || columns == .detailOnly else { continue }
                isFirst = false
                columns = .detailOnly
                try? await Task.sleep(for: .milliseconds(50))
                withAnimation(Motion.standard.current) { columns = .all }
            }
            try? await Task.sleep(for: .milliseconds(400))
        }
        .onChange(of: app.inspectorShown.wrappedValue) { _, shown in
            // Upright the sidebar lies over the map, so it goes when the inspector opens and isn't put back
            // over the map on close.
            if shown, isPortrait, columns != .detailOnly {
                isHidingForTheMap = true
                withAnimation(Motion.standard.current) { columns = .detailOnly }
            }
        }
        // Upright, a place picked in the sidebar puts the sidebar away, so the place is what you see.
        .onChange(of: app.section) {
            guard isPortrait, columns != .detailOnly else { return }
            isHidingForTheMap = true
            withAnimation(Motion.standard.current) { columns = .detailOnly }
        }
        .onChange(of: app.currentSetID) {
            guard isPortrait, app.currentSetID != nil, columns != .detailOnly else { return }
            isHidingForTheMap = true
            withAnimation(Motion.standard.current) { columns = .detailOnly }
        }
        // What the person chose, with the sidebar's button or a swipe: not the app putting the overlay away
        // after a pick or for the inspector, which would otherwise start the next launch hidden.
        .onChange(of: columns) { _, visibility in
            if isHidingForTheMap {
                isHidingForTheMap = false
                return
            }
            // The launch bringing the upright sidebar in, and the split view's own first layout: neither is
            // the person's choice.
            if isOpeningAtLaunch { return }
            switch visibility {
            case .detailOnly: savedSidebar = "hidden"
            case .all, .doubleColumn: savedSidebar = "shown"
            default: break
            }
        }
        #endif
    }

    /// The detail stack's path: the set pages while Sets shows, and nothing for the other sections, which
    /// open songs and transitions in the inspector instead.
    private var detailPath: Binding<[AppRoute]> {
        Binding(
            get: { app.section == .sets ? app.setsPath : [] },
            set: { path in if app.section == .sets { app.setsPath = path } }
        )
    }

    /// Below a column header, the dashed rect's top edge lies along the header's bottom rule: 16pt lower,
    /// as on its other sides, it struck through the first row's title (gate round 3). The overlay insets
    /// the target by 16 all round, so the target starts that much above the rule.
    private func updateDropTarget() {
        var frame = detailFrame
        if dropTopInset > 0 {
            let top = dropTopInset - DropOverlay.inset - DropOverlay.lineWidth / 2
            frame.origin.y += top
            frame.size.height = max(0, frame.height - top)
        }
        if dropTarget != frame { dropTarget = frame }
    }

    /// A row's count: songs, sets and chains together, ideas. None on Map or Import, and none at 0.
    private func sidebarCount(for section: AppSection) -> Int? {
        let count = switch section {
        case .library: library.songs.count
        case .sets: library.setlists.count
        case .ideas: library.ideas.count
        // While songs are being found or read, what's left; nothing once it's done (usability-1 desk read).
        case .importing: backfill.remaining + analysis.missingRemaining
        case .map: 0
        }
        return count > 0 ? count : nil
    }

    /// Sets and chains, most recently edited first.
    private var sidebarSets: [Setlist] {
        library.setlists.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// The row for what's on screen: a set's own row while its page shows, otherwise its place's.
    private var sidebarSelection: Binding<SidebarItem?> {
        Binding(
            // Sets draws its rows' highlights itself (All Sets and each set are buttons), so the list's own
            // selection is only ever a place.
            get: { app.section == .sets ? nil : .section(app.section) },
            set: { item in
                switch item {
                case let .section(section)?:
                    if section == .sets { app.setsPath.removeAll() }
                    app.section = section
                case let .set(id)?:
                    guard app.currentSetID != id else { return }
                    app.showSet(id)
                case nil:
                    break
                }
            }
        )
    }
}

#if os(macOS)
/// A touchscreen MacBook: the sidebar's large rows, so a finger lands on the place it means. Elsewhere the
/// size the person chose in System Settings stays.
private struct TouchSidebarRows: ViewModifier {
    @Environment(\.isTouchScreen) private var isTouchScreen

    func body(content: Content) -> some View {
        content.transformEnvironment(\.sidebarRowSize) { size in
            if isTouchScreen { size = .large }
        }
    }
}
#endif

/// A row in the sidebar: a place, or one set or chain.
enum SidebarItem: Hashable {
    case section(AppSection)
    case set(String)
}

/// "Sets" over the sets, with New Set and New Chain behind its +.
private struct SidebarSetsHeader: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryActions.self) private var actions

    var body: some View {
        HStack {
            Text(.sectionSets)
            Spacer(minLength: 0)
            Menu {
                Button { _ = app.newSet(kind: .set, using: actions) } label: { Text(.commandNewSet) }
                Button { _ = app.newSet(kind: .chain, using: actions) } label: { Text(.commandNewChain) }
            } label: {
                Label { Text(.commandNewSet) } icon: { Image(systemName: "plus") }
                    .labelStyle(.iconOnly)
                    // A full 44pt target, not the glyph's own 18pt (SprintTests audit).
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            } primaryAction: {
                _ = app.newSet(kind: .set, using: actions)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            #if os(macOS)
            .menuIndicator(.hidden)
            #endif
            .fixedSize()
            .help(Text(.commandNewSet))
            .accessibilityIdentifier("sidebar.newSet")
        }
    }
}

/// One set or chain in the sidebar: its glyph, name and song count, with Rename, Duplicate and Delete.
private struct SidebarSetRow: View {
    let setlist: Setlist

    @Environment(AppModel.self) private var app
    @Environment(LibraryActions.self) private var actions

    var body: some View {
        Label {
            HStack(spacing: 8) {
                Text(verbatim: setlist.name)
                    .lineLimit(1)
                Spacer(minLength: 0)
                #if os(iOS)
                if !setlist.items.isEmpty {
                    Text(setlist.items.count, format: .number)
                        .monospacedDigit()
                        .foregroundStyle(Color.ink2)
                }
                #endif
            }
        } icon: {
            // Gold like the places' glyphs (usability-1, 5): the row is a plain button, which drew it blue.
            Image(systemName: setlist.kind.systemImage)
                .foregroundStyle(Color.goldText)
        }
        #if os(macOS)
        .badge(setlist.items.count)
        .listItemTint(.fixed(Color.goldText))
        #endif
        .contextMenu {
            Button { app.requestRenameSet(setlist.id) } label: { Text(.commandRename) }
            Button {
                app.duplicateSet(setlist.id, using: actions)
            } label: { Text(.commandDuplicate) }
            Divider()
            Button(role: .destructive) { app.requestDeleteSet(setlist.id) } label: {
                Text(setlist.kind == .chain ? .commandDeleteChain : .commandDeleteSet)
            }
        }
        .accessibilityIdentifier("sidebar.set.\(setlist.id)")
    }
}

/// A sidebar row: the section, and a count (Library songs, sets and chains, ideas). The Mac shows the
/// count as the system's badge. On iPad the count is drawn in `ink2` beside the label, since the system's
/// badge is the tint at low opacity (3.1:1 on the dark selection, 1.9:1 on the light; gate round 3); at
/// accessibility sizes it's left out so the words keep whole in the column, and each screen's own
/// subtitle still says how many.
private struct SidebarRow: View {
    let section: AppSection
    let count: Int?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        #if os(macOS)
        label
            .badge(countText)
            // Sidebar glyphs in the app's accent, gold, as the macOS HIG has them; the selection stays the
            // system's (docs/design/usability-1.md, 5, revising whole-app ruling c).
            .listItemTint(.fixed(Color.goldText))
        #else
        HStack(spacing: 8) {
            label
            Spacer(minLength: 0)
            if let countText, !dynamicTypeSize.isAccessibilitySize {
                countText
                    .monospacedDigit()
                    .foregroundStyle(Color.ink2)
            }
        }
        #endif
    }

    /// Add Songs' count is what's left to find or read, so it says "2 left": bare, it read as "2 added"
    /// (first-use walk 2026-11-24). The others are totals, bare as the system's.
    private var countText: Text? {
        guard let count else { return nil }
        return section == .importing ? Text(.sidebarImportingLeft(count)) : Text(count, format: .number)
    }

    private var label: some View {
        Label { Text(section.title) } icon: { Image.symbol(section.systemImage) }
    }
}

/// Show Sidebar at the leading edge of each place's root while the sidebar is hidden, upright and in
/// landscape (usability-2, 1). iPadOS draws its own on a pushed page (the set page, beside ‹) but left it
/// off every root: the inspector sits on the detail stack, outside the roots, and with it there the split
/// view's button never reaches the stack's root (taking the inspector off brought it back, 2026-11-18). The
/// inspector stays where it is, since inside the roots iPadOS keeps their titles, search fields and toolbar
/// items out of the bar, and asking for the system's button on a root (`DefaultToolbarItem(kind:
/// .sidebarToggle)`) drew nothing on the Star Map either. So the roots have this one: the system's glyph and
/// name, white as the system draws it. While the sidebar shows, its own bar has the system's Hide Sidebar,
/// so this one goes.
///
/// iPadOS 27.2 draws the system's button on the roots too, so there this one would double it (two Show
/// Sidebar side by side in the App Preview's iPad takes, 2026-12-01). It stays only where the system's is
/// missing: checked on iPadOS 26.5 (missing) and 27.2 (drawn). 27.0 and 27.1 weren't checked, and a
/// missing button costs more than a doubled one, so they keep this one.
private struct RootSidebarButton: ViewModifier {
    @Binding var columns: NavigationSplitViewVisibility

    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 27.2, *) {
            content
        } else {
            ownButton(content)
        }
        #else
        content
        #endif
    }

    #if os(iOS)
    private func ownButton(_ content: Content) -> some View {
        content
            .toolbar {
                if columns == .detailOnly {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            withAnimation(Motion.standard.current) { columns = .all }
                        } label: {
                            Label { Text(.commandShowSidebar) } icon: { Image(systemName: "sidebar.leading") }
                        }
                        .tint(.primary)
                        .accessibilityIdentifier("sidebar.show")
                    }
                    // Its own glass, as the system draws it beside ‹: in One Song it shared Back and
                    // Forward's.
                    ToolbarSpacer(.fixed, placement: .topBarLeading)
                }
            }
    }
    #endif
}

/// The inspector on a page pushed onto the detail stack (a set's page): the stack's own inspector shows
/// only over the stack's root, so on a set page a song or a transition opened nothing (the M1 gate's
/// EditingTests.testTappingABetweenLineOpensItsTransition, on iPad). The Mac gets the same, since it's the
/// same SwiftUI; it wasn't seen on the Mac (its screen was locked), so check it there by hand.
private struct PushedPageInspector: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            .inspector(isPresented: app.inspectorShown) {
                RegularInspector()
                    .inspectorColumnWidth(min: 320, ideal: 360, max: 440)
            }
    }
}

/// What a pushed page on the detail stack carries that its root content does too: the player's glass
/// capsule along the bottom (the root's own is in `RegularRoot`, left as it was).
private struct PlayerCapsuleInset: ViewModifier {
    @Environment(PreviewPlayer.self) private var player

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if player.isLoaded {
                    NowPlayingBar(style: .capsule)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(Motion.standard, value: player.isLoaded)
    }
}

/// The inspector's content: Song for the selected or inspected song, or the transition editor for the
/// transition `editTransition` opened. On iPad a hairline runs down its leading edge, so the map's washed
/// sky (or the table) meets it at an edge rather than stopping dead against the flat night. The Mac's
/// split view draws its own divider there.
private struct RegularInspector: View {
    @Environment(AppModel.self) private var app
    @Environment(LibraryModel.self) private var library

    /// Over a transition opened from a song's links, the way back to that song: "‹ Language" in gold at the
    /// top. Only when that song is one of the transition's ends; otherwise there's nothing to go back to. Without it the song was gone until another row was picked (the 2026-11-24 walk).
    @ViewBuilder
    private var backToSong: some View {
        if case let .transition(id)? = app.inspectorItem, let transition = library.transition(id),
           let songID = app.inspectorSongID, transition.from == songID || transition.to == songID,
           let song = library.song(songID) {
            Button {
                withAnimation(Motion.standard.current) { app.inspectedTransitionID = nil }
            } label: {
                Label {
                    Text(verbatim: song.display.title).lineLimit(1)
                } icon: {
                    Image(systemName: "chevron.left").fontWeight(.semibold)
                }
                .font(.body)
                .foregroundStyle(Color.goldText)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .background(Color.nightNavy)
            .accessibilityLabel(Text(.commandBackTo(song.display.title)))
            .help(Text(.commandBackTo(song.display.title)))
            .accessibilityIdentifier("inspector.backToSong")
        }
    }

    var body: some View {
        Group {
            switch app.inspectorItem {
            case let .song(id):
                SongDetail(id: id, layout: .inspector)
                    .id(id)
            case let .transition(id):
                TransitionEditor(id: id, layout: .inspector)
                    .id(id)
                    .safeAreaInset(edge: .top, spacing: 0) { backToSong }
            case nil:
                switch app.section {
                case .map:
                    SkyInspectorEmpty()
                case .library:
                    // Nothing selected, several, or the selected song just went (an undo took it, another
                    // device deleted it): the same quiet state as the sky's, never an empty grey column.
                    LibraryInspectorEmpty(selected: app.selection.count)
                case .sets, .ideas, .importing:
                    // A set page with nothing selected collapses the inspector (`inspectorShown`); Ideas and
                    // Import have none.
                    Color.clear
                }
            }
        }
        #if os(iOS)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(Color.hairline)
                .frame(width: 1)
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
        #endif
    }
}

extension AppModel {
    /// The inspector, presented: as the user left it, but never beside Ideas or Import, which have nothing to
    /// show in it (on the Mac an empty column stood open beside the Import page, 2026-11-17), and never empty:
    /// a set page with nothing selected collapses it until a song or a transition is (desk
    /// 2026-11-17-whole-app, Mac addendum a). The user's preference stays for the pages that fill it.
    var inspectorShown: Binding<Bool> {
        Binding(
            get: {
                self.isInspectorPresented && self.section.hasInspector
                    && !(self.section == .sets && self.inspectorItem == nil)
            },
            set: { shown in if self.section.hasInspector { self.isInspectorPresented = shown } }
        )
    }
}

/// The inspector beside the sky with no star selected: the hop, unlit, "No star selected", and what a
/// selection shows. Quiet, centred a little above the middle; nothing to press, since the sky is the control.
private struct SkyInspectorEmpty: View {
    var body: some View {
        #if os(macOS)
        InspectorEmpty(title: .inspectorSkyEmptyTitle, detail: .inspectorSkyEmptyClick, identifier: "inspector.sky.empty")
        #else
        InspectorEmpty(title: .inspectorSkyEmptyTitle, detail: .inspectorSkyEmptyTouch, identifier: "inspector.sky.empty")
        #endif
    }
}

/// The inspector beside the Library with no one song selected, the sky's state in the Library's words: "No
/// song selected" (or "3 songs selected"), and what selecting one shows.
private struct LibraryInspectorEmpty: View {
    let selected: Int

    var body: some View {
        let title: LocalizedStringResource = selected > 1 ? .inspectorLibraryEmptySeveral(selected) : .inspectorLibraryEmptyTitle
        #if os(macOS)
        InspectorEmpty(title: title, detail: .inspectorLibraryEmptyClick, identifier: "inspector.library.empty")
        #else
        InspectorEmpty(title: title, detail: .inspectorLibraryEmptyTouch, identifier: "inspector.library.empty")
        #endif
    }
}

/// The inspector with nothing to show: a title in ink2 and a line under it, with no mark, as Apple's inspectors
/// do (docs/design/about-icon). Quiet, centred a little above the middle, on the night.
private struct InspectorEmpty: View {
    let title: LocalizedStringResource
    let detail: LocalizedStringResource
    let identifier: String

    var body: some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.ink2)
            Text(detail)
        }
        .font(.subheadline)
        .foregroundStyle(Color.ink2)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 32)
        // No minimum of its own: the wrapped text's height depends on the column's width, and a minimum that
        // moved with it set the Mac's split view resizing the column in a loop until AppKit stopped the app
        // ("more Update Constraints in Window passes than there are views"), the moment the Library's
        // inspector went from a deleted song to this.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        // Optical centre: a touch above the middle, where the eye expects it in a tall column.
        .padding(.bottom, 60)
        .background(Color.nightNavy)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier)
    }
}
