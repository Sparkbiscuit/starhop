import MusicKit
import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Add from Apple Music: the user's library playlists, then their songs, then in.
///
/// 1. **Playlists.** Before Apple Music is allowed, one plain line says why and Continue shows the system's
///    prompt (`AppleMusic.requestAccess`); a no is explained with a way to Settings. Allowed, the library's
///    playlists list A to Z with their cover, name and song count; a tap ticks one, as many as you like.
///    "Show Songs" goes on.
/// 2. **Songs.** The songs of the playlists picked, each with its cover (a tap on it plays the preview) and a
///    tick. A song the library has says "In library" in place of its tick: adding it again changes nothing.
///    "Also make a set from it" is on, and makes a set from each playlist, named for it. "Add 24 Songs".
/// 3. **Done.** What came in and the sets made, and Done. Once a set was made, Open Set is the gold button and
///    Done sits beside it (1.1.1): it closes the sheet and opens the set's page, the first one's when there are
///    several (`AppModel.openMadeSets`).
///
/// Adding goes through `SourceImporter`, which merges with what's there, and the sets through `LibraryActions`,
/// so the window's Undo takes them out. The screen reads `AppleMusic`, `LibraryModel`, `LibraryActions` and
/// `AppModel` (for Open Set) from the environment: `onDone` closes it (Cancel and Done both call it).
///
/// - iPhone and iPad: a navigation stack in the sheet (Cancel in the bar, the gold button over the bottom).
/// - Mac: a 520×640 sheet with its own header and footer, like the Song Picker's, since it has no bar.
struct PlaylistImportView: View {
    let onDone: () -> Void

    init(onDone: @escaping () -> Void) {
        self.onDone = onDone
    }

    @Environment(AppleMusic.self) private var music
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    /// For the done page's Open Set, which opens the set made.
    @Environment(AppModel.self) private var app
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model = PlaylistImportModel()
    #if os(iOS)
    @State private var path: [Page] = []
    #else
    @State private var page: Page = .playlists
    #endif

    enum Page: Hashable {
        case playlists
        case songs
        case done
    }

    // MARK: - Body

    var body: some View {
        Group {
            #if os(iOS)
            phone
            #else
            mac
            #endif
        }
        .background(Color.nightNavy)
        .task(id: music.status) {
            if music.status == .authorized { await model.loadPlaylists(using: music) }
        }
        .onChange(of: scenePhase) { _, phase in
            // Back from Settings, with the answer changed.
            if phase == .active { music.refreshStatus() }
        }
        #if DEBUG
        // `-StarhopPlaylistImportDone "<set>|<set>"` (UI tests and gate frames): straight to the done page, as if
        // those playlists had come in as sets (`PlaylistImportModel.debugFinish`). Apple Music isn't asked.
        .task {
            guard let names = DebugFlags.string("StarhopPlaylistImportDone") else { return }
            await library.open()
            model.debugFinish(setNames: names.split(separator: "|").map(String.init), library: library, actions: actions)
        }
        #endif
        .onChange(of: model.outcome) { _, outcome in
            guard outcome != nil else { return }
            #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            path.append(.done)
            #else
            withAnimation(Motion.standard.current) { page = .done }
            #endif
        }
    }

    // MARK: - iPhone and iPad

    #if os(iOS)
    private var phone: some View {
        NavigationStack(path: $path) {
            playlistsPage
                .navigationTitle(Text(.appleMusicImportTitle))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .cancel) { onDone() }
                    }
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if showsShowSongs {
                        BottomBar { showSongsButton }
                    }
                }
                .navigationDestination(for: Page.self) { destination in
                    switch destination {
                    case .songs:
                        songsPage
                            .navigationTitle(songsTitle)
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                if model.songsPhase == .loaded, model.totalSongs > 0, !model.newKeys.isEmpty {
                                    ToolbarItem(placement: .primaryAction) { tickAllButton }
                                }
                            }
                            .safeAreaInset(edge: .bottom, spacing: 0) {
                                if model.songsPhase == .loaded, model.totalSongs > 0 {
                                    BottomBar { addControls }
                                }
                            }
                    case .done, .playlists:
                        donePage
                            .navigationBarBackButtonHidden(true)
                            .safeAreaInset(edge: .bottom, spacing: 0) {
                                BottomBar { doneButtons }
                            }
                    }
                }
        }
    }
    #endif

    // MARK: - Mac

    #if os(macOS)
    private var mac: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                (page == .songs ? songsTitle : Text(.appleMusicImportTitle))
                    .font(.headline)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                if page == .songs, model.songsPhase == .loaded, !model.newKeys.isEmpty {
                    tickAllButton
                        .buttonStyle(.plain)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.goldText)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)
            Divider()
            Group {
                switch page {
                case .playlists: playlistsPage
                case .songs: songsPage
                case .done: donePage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            macFooter
        }
        .frame(width: 520, height: 640)
    }

    private var macFooter: some View {
        HStack(spacing: 8) {
            switch page {
            case .playlists:
                Spacer(minLength: 0)
                Button(role: .cancel) { onDone() }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.glass)
                if showsShowSongs { showSongsButton }
            case .songs:
                if model.songsPhase == .loaded, model.totalSongs > 0 {
                    makeSetToggle
                }
                Spacer(minLength: 0)
                Button { goBack() } label: { Text(.commandBack) }
                    .buttonStyle(.glass)
                    .keyboardShortcut(.cancelAction)
                if model.songsPhase == .loaded, model.totalSongs > 0 { addButton }
            case .done:
                Spacer(minLength: 0)
                if let setIDs = madeSetIDs {
                    secondaryDoneButton
                    openSetButton(setIDs)
                } else {
                    doneButton
                }
            }
        }
        .controlSize(.large)
        .padding(12)
    }
    #endif

    // MARK: - Pages

    /// The playlists page, or what stands in for it until Apple Music is allowed.
    @ViewBuilder
    private var playlistsPage: some View {
        switch music.status {
        case .notDetermined:
            StatePage(symbol: "music.note.list", title: .appleMusicImportAccessTitle, message: .appleMusicImportAccessMessage) {
                GoldButton(title: .appleMusicImportAccessContinue) {
                    Task { await music.requestAccess() }
                }
                .accessibilityIdentifier("appleMusicImport.continue")
            }
        case .denied:
            StatePage(symbol: "music.note.list", title: .appleMusicImportDeniedTitle, message: deniedMessage) {
                GoldButton(title: settingsTitle, action: openSettings)
            }
        case .restricted:
            StatePage(symbol: "music.note.list", title: .appleMusicImportRestrictedTitle, message: .appleMusicImportRestrictedMessage)
        case .authorized:
            switch model.playlistsPhase {
            case .loading:
                Loading(.appleMusicImportLoading)
            case .failed:
                StatePage(symbol: "exclamationmark.triangle", title: .appleMusicImportFailedTitle) {
                    TryAgainButton { Task { await model.loadPlaylists(using: music) } }
                }
            case .loaded where model.playlists.isEmpty:
                StatePage(symbol: "music.note.list", title: .appleMusicImportEmptyTitle, message: .appleMusicImportEmptyMessage)
            case .loaded:
                playlistList
            }
        }
    }

    private var playlistList: some View {
        List {
            ForEach(model.playlists) { playlist in
                PlaylistRow(
                    playlist: playlist,
                    count: music.songCounts[playlist.id],
                    isPicked: model.pickedIDs.contains(playlist.id)
                ) {
                    Haptics.selection()
                    model.togglePlaylist(playlist)
                }
                .task { _ = await music.songCount(of: playlist) }
                .listRowBackground(Color.clear)
                #if os(iOS)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                #endif
                .listRowSeparatorTint(.hairline)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var showsShowSongs: Bool {
        music.status == .authorized && model.playlistsPhase == .loaded && !model.playlists.isEmpty
    }

    private var showSongsButton: some View {
        GoldButton(title: .appleMusicImportShowSongs) {
            model.beginSongs()
            #if os(iOS)
            path.append(.songs)
            #else
            withAnimation(Motion.standard.current) { page = .songs }
            #endif
        }
        .disabled(model.pickedIDs.isEmpty)
        .accessibilityIdentifier("appleMusicImport.showSongs")
    }

    // MARK: Songs

    private var songsTitle: Text {
        let picked = model.pickedPlaylists
        if picked.count == 1, let only = picked.first {
            return Text(verbatim: only.name)
        }
        return Text(.appleMusicImportSongsTitle)
    }

    private var songsPage: some View {
        Group {
            switch model.songsPhase {
            case .loading:
                Loading(.appleMusicImportSongsLoading)
            case .failed:
                StatePage(symbol: "exclamationmark.triangle", title: .appleMusicImportSongsFailedTitle) {
                    TryAgainButton {
                        model.beginSongs()
                        Task { await model.loadSongs(using: music, library: library) }
                    }
                }
            case .loaded where model.totalSongs == 0:
                StatePage(symbol: "music.note.list", title: .appleMusicImportSongsEmptyTitle)
            case .loaded:
                songList
            }
        }
        // `beginSongs()` set it loading when the page was asked for; the page itself reads the songs.
        .task {
            if model.songsPhase == .loading { await model.loadSongs(using: music, library: library) }
        }
    }

    private var songList: some View {
        List {
            ForEach(model.groups) { group in
                if model.groups.count > 1 {
                    Section {
                        rows(of: group)
                    } header: {
                        HStack(spacing: 8) {
                            Text(verbatim: group.playlist.name)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(.libraryCount(group.rows.count))
                                .monospacedDigit()
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.ink2)
                        .textCase(nil)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                        .nightListHeader()
                    }
                } else {
                    rows(of: group)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func rows(of group: PlaylistImportModel.PlaylistSongs) -> some View {
        ForEach(group.rows) { row in
            SongImportRow(row: row, isTicked: model.isTicked(row)) {
                Haptics.selection()
                withAnimation(Motion.standard.current) { model.toggle(row) }
            }
            .listRowBackground(Color.clear)
            #if os(iOS)
            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            #endif
            .listRowSeparatorTint(.hairline)
        }
    }

    private var tickAllButton: some View {
        Button {
            withAnimation(Motion.standard.current) { model.tickAll(!model.areAllNewTicked) }
        } label: {
            Text(model.areAllNewTicked ? .appleMusicImportSelectNone : .appleMusicImportSelectAll)
        }
        .accessibilityIdentifier("appleMusicImport.tickAll")
    }

    private var makeSetToggle: some View {
        Toggle(isOn: $model.makesSet) {
            Text(model.pickedIDs.count > 1 ? .appleMusicImportMakeSetMany : .appleMusicImportMakeSetOne)
        }
        .toggleStyle(.switch)
        .fixedSize()
        .disabled(model.isAdding)
        .accessibilityIdentifier("appleMusicImport.makeSet")
    }

    /// Add, and the switch above it (iPhone and iPad).
    private var addControls: some View {
        VStack(spacing: 12) {
            makeSetToggle
                .fixedSize(horizontal: false, vertical: true)
            if model.addFailed {
                Text(.appleMusicImportAddFailed)
                    .font(.footnote)
                    .foregroundStyle(.ink2)
            }
            addButton
        }
    }

    private var canAdd: Bool {
        model.tickedNewCount > 0 || (model.makesSet && model.groups.contains { !$0.rows.isEmpty })
    }

    private var addTitle: LocalizedStringResource {
        if model.tickedNewCount > 0 { return .appleMusicImportAdd(model.tickedNewCount) }
        if model.makesSet, canAdd { return .appleMusicImportAddSets(model.groups.filter { !$0.rows.isEmpty }.count) }
        return .appleMusicImportAddNone
    }

    private var addButton: some View {
        GoldButton(title: addTitle, isWorking: model.isAdding) {
            Task { await model.add(library: library, actions: actions) }
        }
        .disabled(!canAdd || model.isAdding)
        .accessibilityIdentifier("appleMusicImport.add")
    }

    // MARK: Done

    private var donePage: some View {
        let outcome = model.outcome
        return ContentUnavailableView {
            Label {
                Text(doneTitle)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            } icon: {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(.goldText)
            }
        } description: {
            if let names = outcome?.setNames, !names.isEmpty {
                Group {
                    if names.count == 1, let only = names.first {
                        Text(.appleMusicImportDoneSet(only))
                    } else {
                        Text(.appleMusicImportDoneSets(names.count))
                    }
                }
                // One line, cut in the middle, below accessibility sizes (N8); at them it wraps whole, as a file's
                // summary lines do, so the set's name (what Open Set opens) is never the part that's lost.
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                .truncationMode(.middle)
                .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var doneTitle: LocalizedStringResource {
        guard let added = model.outcome?.added, added > 0 else { return .appleMusicImportDoneNothingNew }
        return .appleMusicImportDoneAdded(added)
    }

    /// The sets the add made, when it made any: the done page then leads with Open Set.
    private var madeSetIDs: [String]? {
        guard let ids = model.outcome?.setIDs, !ids.isEmpty else { return nil }
        return ids
    }

    /// Done alone, in gold; or, once a set was made, Open Set in gold with Done beside it at its own width, and the gold
    /// one over Done at accessibility sizes (`DoneAndGoldLayout`, 1.1.1).
    @ViewBuilder
    private var doneButtons: some View {
        if let setIDs = madeSetIDs {
            DoneAndGoldLayout(stacks: dynamicTypeSize.isAccessibilitySize) {
                secondaryDoneButton
                openSetButton(setIDs)
            }
        } else {
            doneButton
        }
    }

    private var doneButton: some View {
        GoldButton(title: .actionDone) { onDone() }
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("appleMusicImport.done")
    }

    /// Done beside Open Set: the system's plain glass, as Paste Notes' summary has it.
    private var secondaryDoneButton: some View {
        Button { onDone() } label: {
            Text(.actionDone)
                .font(.body.weight(.semibold))
                .foregroundStyle(.ink1)
                #if os(iOS)
                // The row's full width under Open Set at accessibility sizes.
                .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? .infinity : nil)
                #endif
                .padding(.horizontal, 10)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .keyboardShortcut(.cancelAction)
        .accessibilityIdentifier("appleMusicImport.done")
    }

    /// Open Set: closes the sheet and opens the set's page (the first one's, with several).
    private func openSetButton(_ setIDs: [String]) -> some View {
        GoldButton(title: .importOpenSet) {
            app.openMadeSets(setIDs)
            onDone()
        }
        .keyboardShortcut(.defaultAction)
        .accessibilityIdentifier("appleMusicImport.openSet")
    }

    // MARK: - Actions

    private func goBack() {
        #if os(macOS)
        withAnimation(Motion.standard.current) { page = .playlists }
        #endif
    }

    private var deniedMessage: LocalizedStringResource {
        #if os(iOS)
        .appleMusicImportDeniedMessage
        #else
        .appleMusicImportDeniedSystemMessage
        #endif
    }

    private var settingsTitle: LocalizedStringResource {
        #if os(iOS)
        .appleMusicImportDeniedSettings
        #else
        .appleMusicImportDeniedSystemSettings
        #endif
    }

    private func openSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        #else
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Media") {
            NSWorkspace.shared.open(url)
        }
        #endif
    }
}

// MARK: - Presenting

extension View {
    /// Presents the Apple Music playlist import as a sheet: a form sheet on iPhone and iPad, a 520×640 sheet
    /// on the Mac. `PlaylistImportView.onDone` closes it.
    /// `onDismiss` runs once the sheet has gone, as an import's Open Set needs (`AppModel.importSheetDidDismiss`).
    func playlistImportSheet(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            PlaylistImportView { isPresented.wrappedValue = false }
                .preferredColorScheme(.dark)
                #if os(iOS)
                .presentationDetents([.large])
                .presentationSizing(.form)
                #endif
        }
    }
}

// MARK: - Parts

/// A gold button (goldInk on starGold, never white on gold) that fills its row on touch and keeps a
/// natural width on the Mac. A spinner replaces its words while it works, and it keeps its size.
private struct GoldButton: View {
    let title: LocalizedStringResource
    var isWorking = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title)
                    .opacity(isWorking ? 0 : 1)
                if isWorking {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.goldInk)
                }
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(.goldInk)
            #if os(iOS)
            .frame(maxWidth: .infinity)
            #endif
            .padding(.horizontal, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(.starGold)
        .controlSize(.large)
    }
}

/// "Try Again" in a failed state: the app's plain button for it.
private struct TryAgainButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) { Text(.actionTryAgain) }
            .buttonStyle(.bordered)
            .tint(.primary)
            .controlSize(.large)
    }
}

/// What sits under the page on iPhone and iPad: a hairline, then the controls, 20pt from the sides.
#if os(iOS)
private struct BottomBar<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        content
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity)
            .background(Color.nightNavy)
            .overlay(alignment: .top) {
                Rectangle().fill(Color.hairline).frame(height: 1 / displayScale)
            }
    }
}
#endif

/// A spinner and a line, centred.
private struct Loading: View {
    let message: LocalizedStringResource

    init(_ message: LocalizedStringResource) {
        self.message = message
    }

    var body: some View {
        VStack(spacing: 14) {
            ProgressView()
                .controlSize(.large)
            Text(message)
                .font(.headline)
                .foregroundStyle(.ink2)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// An empty or blocked state, as the Library's: a glyph, the title in the empty-state type, a line, and the
/// gold button when there's something to press.
private struct StatePage<Actions: View>: View {
    let symbol: String
    let title: LocalizedStringResource
    var message: LocalizedStringResource?
    @ViewBuilder let actions: Actions

    init(
        symbol: String, title: LocalizedStringResource, message: LocalizedStringResource? = nil,
        @ViewBuilder actions: () -> Actions
    ) {
        self.symbol = symbol
        self.title = title
        self.message = message
        self.actions = actions()
    }

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(title)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            } icon: {
                Image(systemName: symbol)
                    .foregroundStyle(.ink3)
            }
        } description: {
            if let message {
                Text(message)
                    .foregroundStyle(.ink2)
            }
        } actions: {
            actions
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension StatePage where Actions == EmptyView {
    init(symbol: String, title: LocalizedStringResource, message: LocalizedStringResource? = nil) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}

/// One playlist: its cover, name and how many songs, and a tick at the end when it's picked. At least 60pt
/// tall; the whole row is the button. The count reads where it will be before it's known, so the row
/// doesn't change height.
private struct PlaylistRow: View {
    let playlist: AppleMusicPlaylist
    let count: Int?
    let isPicked: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                PlaylistCover(artwork: playlist.artwork, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: playlist.name)
                        .font(.body)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(.libraryCount(count ?? 0))
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.ink2)
                        .opacity(count == nil ? 0 : 1)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Tick(isOn: isPicked)
            }
            .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: playlist.name))
        .accessibilityValue(count.map { Text(.libraryCount($0)) } ?? Text(verbatim: ""))
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("appleMusicImport.playlist.\(playlist.id)")
    }
}

/// A playlist's cover: MusicKit draws it (the library's artwork has no web address), over the app's own
/// placeholder until it arrives.
private struct PlaylistCover: View {
    let artwork: Artwork?
    let size: CGFloat

    var body: some View {
        ZStack {
            ArtworkPlaceholder(key: nil, size: size)
            if let artwork {
                ArtworkImage(artwork, width: size, height: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// The gold check of a picked row, or an empty ring.
private struct Tick: View {
    let isOn: Bool
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 24

    var body: some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(.system(size: size * 0.92, weight: .regular))
            .foregroundStyle(isOn ? Color.goldText : Color.ink3)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// One song to import: the cover (a tap plays the preview), the title and artists, and at the end a tick, or
/// "In library" for a song that's there already. At least 60pt tall.
private struct SongImportRow: View {
    let row: PlaylistImportModel.SongRow
    let isTicked: Bool
    let onToggle: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var stacksMark: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        HStack(alignment: stacksMark ? .top : .center, spacing: 12) {
            PreviewButton(song: row.song, style: .artwork, artSize: 44, isListRow: true)
            if row.isInLibrary {
                content
                    .accessibilityElement(children: .combine)
            } else {
                Button(action: onToggle) { content }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isTicked ? .isSelected : [])
                    .accessibilityIdentifier("appleMusicImport.song.\(row.key)")
            }
        }
        .frame(minHeight: 60)
    }

    private var content: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: row.song.display.title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(stacksMark ? nil : 1)
                Text(verbatim: row.song.display.artists)
                    .font(.subheadline)
                    .foregroundStyle(.ink2)
                    .lineLimit(stacksMark ? nil : 1)
                if row.isInLibrary, stacksMark {
                    inLibrary
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if row.isInLibrary {
                if !stacksMark { inLibrary }
            } else {
                Tick(isOn: isTicked)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var inLibrary: some View {
        Text(.appleMusicImportInLibrary)
            .font(.subheadline)
            .foregroundStyle(.ink2)
            .lineLimit(1)
            .fixedSize()
    }
}

#if DEBUG
#Preview("Dark") {
    let library = LibraryModel()
    PlaylistImportView(onDone: {})
        .environment(AppleMusic())
        .environment(library)
        .environment(LibraryActions(library: library))
        .environment(PreviewPlayer())
        .preferredColorScheme(.dark)
}
#endif
