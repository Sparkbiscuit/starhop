import StarhopCore
import StarhopStore
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The menu bar (docs/design/m1-screens.md, Keyboard and menus), on the Mac and on iPad with a keyboard.
/// Each command acts on the key window's `AppModel` and edits through its `LibraryActions`, so every edit
/// is an undo step named in the Edit menu ("Undo Delete Transition"). Undo and Redo are the system's.
///
/// - **Starhop:** after About Starhop, Give a Friend Two Weeks of Pro… on the Mac while the offer lasts
///   (`GiftOffer`), then Starhop Pro… and Redeem Code….
/// - **File:** every way in, as the Add Songs page lists them (Jot a Transition ⌘N, Add from Apple Music…,
///   Paste Notes… ⇧⌘V, Import a File… ⌘O, Import from djay… on the Mac), then New Window ⌥⌘N, New Set ⇧⌘N
///   and New Chain ⌥⇧⌘N; on the Mac, Back Up Library and Share This Week (while the week has a save).
/// - **Edit:** Delete ⌫ removes the selected set song, deletes the selected idea, or asks to delete the
///   Library's selected song: the Mac's own Delete item (`RootView`'s `onDeleteCommand`), and on iPad this
///   menu's (UIKit's comes out, MainMenuSetup.swift).
/// - **Go:** Back ⌘[ and Forward ⌘] (One Song's songs), Go to Song… ⌘K.
/// - **Song:** Play Preview Space, Show in Star Map ⌘L, Find a Path… ⌥⌘P, Open in Apple Music, Add Next… N,
///   Add Before… ⇧N, Add to Set ▸ (New Set, then every set and chain).
/// - **Transition:** Rating ▸ (0 to 5), Status ▸, Technique ▸, Favorite or Unfavorite, Share as Image (the Mac; a submenu of share services, so no ellipsis),
///   Delete Transition ⌘⌫, for the transition in the sheet or the inspector (`AppModel.currentTransitionID`).
/// - **Set:** Add Songs…, Move Up ⌥⌘↑, Move Down ⌥⌘↓, Remove from Set, Rename, Duplicate, Delete Set, on a
///   set page (`AppModel.currentSetID`); Move and Remove need a selected song.
///
/// Plain keys (Space, N, ⇧N, 0 to 5, ⌫) and ⌘⌫ are off while a text field has focus
/// (`AppModel.isEditingText`), so the field gets them, and while the import sheet is up. No global key
/// monitor. On iPad and iPhone, Open Backup… and Find… come from `StarhopAppDelegate` instead: UIKit's own
/// Open... and Find hold ⌘O and ⌘F there, and throw these out.
@MainActor
struct StarhopCommands: Commands {
    let library: LibraryModel
    let player: PreviewPlayer
    /// Passed in, not read from the environment: menus don't inherit it.
    let booth: BoothModel
    /// The music files' reading, for the Song menu's Read File Again and Locate File….
    let fileReading: FullTrackQueue
    /// Starhop Pro, for View ▸ Booth when no main window is key (`openBooth`).
    let pro: ProStore
    /// The sample sky: File ▸ Leave the Sample while it shows, and no Back Up Library or Transition ▸ Share as Image
    /// (nothing shares from it).
    let sampleSky: SampleSky

    @FocusedValue(AppModel.self) private var app
    @FocusedValue(LibraryActions.self) private var actions
    @FocusedValue(ImportModel.self) private var importer
    @FocusedValue(\.mapView) private var mapView
    @FocusedValue(\.boothBack) private var boothBack
    #if os(macOS)
    @Environment(\.openWindow) private var openWindow
    #endif

    /// The key window's Booth cover is up (iPhone and iPad): the page under it isn't there to act on, so the
    /// commands for songs, sets, transitions, places and the map wait until Booth closes. A hardware keyboard's
    /// N, a digit or Delete would otherwise reach the page behind the night. Jot stays on (`canJot`), since
    /// jotting mid-night is a real use, and it comes up inside Booth. The Mac's Booth is a window of its own
    /// with no `AppModel`, where these are off already.
    private var isCovered: Bool { app?.isBoothPresented == true }

    /// A library to act on: it has songs, and its screen isn't under Booth.
    private var hasLibrary: Bool { !library.isEmpty && !isCovered }

    /// The map's zoom and Fit work while the map is on screen with a library.
    private var isMapShowing: Bool { app?.section == .map && hasLibrary }

    /// The key window's Star Map is in One Song, where Back and Forward walk its songs (iPad and the Mac: the
    /// iPhone has no focus-history Back).
    private var isOneSongShowing: Bool {
        app?.section == .map && app?.isCompact == false && mapView?.wrappedValue == .oneSong && !isCovered
    }

    private var commandSong: Song? {
        isCovered ? nil : app?.commandSongID.flatMap { library.song($0) }
    }

    /// Edits need a window and an open library, with its page showing.
    private var canEdit: Bool {
        app != nil && actions != nil && library.phase == .ready && !isCovered
    }

    /// Jot a Transition needs a window and an open library, and works under Booth's cover too.
    private var canJot: Bool {
        app != nil && actions != nil && library.phase == .ready
    }

    /// Whether a plain-key shortcut may fire: not while a text field has focus (Booth's search sets it too) or
    /// the import sheet is up, and not under Booth's cover.
    private var plainKeysAllowed: Bool {
        app?.isEditingText != true && importer?.isSheetPresented != true && !isCovered
    }

    private var currentTransition: StarhopCore.Transition? {
        isCovered ? nil : app?.currentTransitionID.flatMap { library.transition($0) }
    }

    private var currentSet: Setlist? {
        isCovered ? nil : app?.currentSetID.flatMap { library.setlist($0) }
    }

    /// The selected song on the set page, by slot, and where it sits.
    private var selectedSlot: (setID: String, itemID: String, index: Int, count: Int)? {
        guard let set = currentSet, let itemID = app?.selectedSetItemID,
              let index = set.items.firstIndex(where: { $0.itemID == itemID })
        else { return nil }
        return (set.id, itemID, index, set.items.count)
    }

    private func openBooth() {
        // Booth is Pro. With no window's model (the Booth window or Settings is key, or every main window is
        // closed) there's nowhere to put the plans sheet, so only Pro gets through: a night left open when Pro
        // lapsed doesn't reopen from here.
        if let app {
            guard app.allows(.feature(.booth)) else { return }
        } else if !pro.isPro {
            return
        }
        if booth.night?.played.isEmpty != false {
            if let song = commandSong {
                booth.start(song: song.id)
            } else if let set = currentSet {
                booth.start(set: set)
            } else {
                booth.resumeOrEmpty()
            }
        }
        #if os(macOS)
        BoothWindow.wasAsked = true
        openWindow(id: BoothWindow.id)
        #else
        app?.isBoothPresented = true
        #endif
    }

    var body: some Commands {
        // Starhop ▸ Starhop Pro… and Redeem Code…, under About (docs/design/plans-screen.md, Ways in). The
        // plans sheet opens in the key window.
        CommandGroup(after: .appInfo) {
            #if os(macOS)
            // Give a Friend Two Weeks of Pro…, right after About Starhop, for everyone, free or Pro, until the
            // offer ends (docs/design/gift-pro.md): the system's share with the offer's words and link. The Mac's
            // menu only: iPad has About's row.
            if GiftOffer.isAvailable() {
                GiftShareLink {
                    Text(.giftTitle)
                }
            }
            #endif
            Button {
                app?.presentPlans(.upgrade)
            } label: {
                Text(.commandStarhopPro)
            }
            .disabled(app == nil)
            Button {
                app?.isRedeemCodePresented = true
            } label: {
                Text(.commandRedeemCode)
            }
            .disabled(app == nil)
        }
        #if os(macOS)
        // Help ▸ Show Welcome: onboarding again in the key window, without the plans screen at its end.
        CommandGroup(after: .help) {
            Button {
                app?.showsWelcome = true
            } label: {
                Text(.commandShowWelcome)
            }
            .disabled(app == nil)
        }
        #endif
        // Every way in, in the Add Songs page's order (docs/design/usability-1.md, 8): Jot a Transition takes
        // ⌘N, as a new note does in Notes, since it's the thing Starhop is for; then Apple Music, Paste Notes,
        // a file and djay. New Window moves to ⌥⌘N on the Mac, after them with New Set and New Chain.
        CommandGroup(replacing: .newItem) {
            Button {
                // Under Booth's cover the page beneath isn't what was heard: it starts empty, as the Action
                // button's does, and presents inside Booth.
                if isCovered { app?.jotFromOutside() } else { app?.jot() }
            } label: {
                Text(.commandJot)
            }
            .keyboardShortcut("n")
            .disabled(!canJot)
            Button {
                app?.isPlaylistImportPresented = true
            } label: {
                Text(.addFromAppleMusic)
            }
            .disabled(!canEdit)
            Button {
                app?.isPasteNotesPresented = true
            } label: {
                Text(.addPasteNotes)
            }
            .keyboardShortcut("v", modifiers: [.command, .shift])
            .disabled(!canEdit)
            // Read Screenshots… after Paste Notes…, with no shortcut (docs/design/screenshot-import.md).
            Button {
                app?.isScreenshotPickerPresented = true
            } label: {
                Text(.addReadScreenshots)
            }
            .disabled(!canEdit)
            #if os(macOS)
            Button {
                importer?.presentImporter()
            } label: {
                Text(.commandImportFile)
            }
            .keyboardShortcut("o")
            .disabled(importer == nil || importer?.isBusy == true)
            Button {
                importer?.importFromDjay()
            } label: {
                Text(.commandImportFromDjay)
            }
            .disabled(importer == nil || importer?.isBusy == true)
            Divider()
            Button {
                openWindow(id: StarhopApp.mainWindowID)
            } label: {
                Text(.commandNewWindow)
            }
            .keyboardShortcut("n", modifiers: [.command, .option])
            #else
            Divider()
            #endif
            Button {
                if let actions { app?.newSet(kind: .set, using: actions) }
            } label: {
                Text(.commandNewSet)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .disabled(!canEdit)
            Button {
                if let actions { app?.newSet(kind: .chain, using: actions) }
            } label: {
                Text(.commandNewChain)
            }
            .keyboardShortcut("n", modifiers: [.command, .shift, .option])
            .disabled(!canEdit)
            // Leave the Sample (docs/design/sample-sky.md, How it goes): at once, back to the empty Star Map.
            if sampleSky.isShowing {
                Divider()
                Button {
                    sampleSky.leave()
                } label: {
                    Text(.sampleLeave)
                }
            }
        }
        #if os(macOS)
        CommandGroup(after: .newItem) {
            // Not while the sample shows: a sample is never sent anywhere as someone's own.
            if !sampleSky.isShowing {
                Divider()
                BackupShareLink()
                    .environment(library) // menus don't inherit the window's environment
                // Share This Week under it, a submenu of share services, while the week has a save
                // (docs/design/week-card.md, Where it's offered).
                if WeekCard.isOffered(in: library, now: .now) {
                    WeekShareLink(library: library)
                }
            }
        }
        #endif

        #if os(macOS)
        CommandGroup(after: .textEditing) {
            Button {
                app?.find()
            } label: {
                Text(.commandFind)
            }
            .keyboardShortcut("f")
            .disabled(app == nil || !hasLibrary || app?.canFind != true)
        }
        #else
        #if os(iOS)
        // Undo and Redo on iPad with a keyboard: UIKit's own send `undo:` along the responder chain, which
        // reaches nothing when no field has focus (most of the time), so ⌘Z did nothing (packet G's
        // EditingTests, and by hand on the simulator). These go to the window's undo manager directly; a
        // text field's typing is on the same manager. The Mac's Edit menu reaches it through the window.
        CommandGroup(replacing: .undoRedo) {
            // In Booth, ⌘Z is Back (the last Mixed In taken back), not the library's Undo.
            Button {
                if let boothBack { boothBack.perform() } else { actions?.undoManager?.undo() }
            } label: {
                if boothBack != nil {
                    Text(.commandBack)
                } else {
                    Text(verbatim: actions?.undoManager?.undoMenuItemTitle ?? UndoManager().undoMenuItemTitle)
                }
            }
            .keyboardShortcut("z")
            .disabled(boothBack.map { !$0.canGoBack } ?? (actions?.undoManager == nil))
            Button {
                actions?.undoManager?.redo()
            } label: {
                Text(verbatim: actions?.undoManager?.redoMenuItemTitle ?? UndoManager().redoMenuItemTitle)
            }
            .keyboardShortcut("z", modifiers: [.command, .shift])
            .disabled(boothBack != nil || actions?.undoManager == nil)
        }
        #endif

        CommandGroup(after: .pasteboard) {
            Button {
                if let app { actions?.deleteSelection(in: app) }
            } label: {
                Text(.commandDelete)
            }
            .keyboardShortcut(.delete, modifiers: [])
            .disabled(app.flatMap { actions?.deletableSelection(in: $0) } == nil)
        }
        #endif

        CommandGroup(before: .sidebar) {
            // ⌘1 to ⌘5, in the sidebar's order. An iPhone has no tab for Ideas or Import.
            ForEach(Array(AppSection.sidebar.enumerated()), id: \.element) { index, section in
                Button {
                    app?.show(section)
                } label: {
                    Text(section.title)
                }
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                .disabled(app == nil || isCovered || (app?.isCompact == true && !section.isCompactTab))
            }
            Divider()
            Button {
                app?.toggleInspector()
            } label: {
                Text(app?.isInspectorPresented == true ? .commandHideInspector : .commandShowInspector)
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(app == nil || app?.isCompact == true || !hasLibrary)
            Divider()
            Button {
                app?.requestMap(.zoomIn)
            } label: {
                Text(.commandZoomIn)
            }
            .keyboardShortcut("+")
            .disabled(!isMapShowing)
            Button {
                app?.requestMap(.zoomOut)
            } label: {
                Text(.commandZoomOut)
            }
            .keyboardShortcut("-")
            .disabled(!isMapShowing)
            Button {
                app?.requestMap(.fit)
            } label: {
                Text(.commandFitMap)
            }
            .keyboardShortcut("0")
            .disabled(!isMapShowing)
            Divider()
            // View > Booth (docs/design/booth.md, Entry points): resumes the open night, or starts from the
            // selected song or the set on screen; the Booth window on the Mac, the cover on iPad.
            Button {
                openBooth()
            } label: {
                Text(.boothTitle)
            }
            .keyboardShortcut("b", modifiers: [.command, .shift])
            .disabled(app == nil && (booth.night == nil || !pro.isPro))
            Divider()
        }

        // Back and Forward walk the songs One Song has shown, as a browser's do (docs/design/usability-1.md,
        // 4), so they work only there. Keys, Links and One Song are the View menu's (`NetworkCommands`).
        CommandMenu(Text(.menuGo)) {
            Button {
                app?.goBack()
            } label: {
                Text(.commandBack)
            }
            .keyboardShortcut("[")
            .disabled(app?.canGoBack != true || !isOneSongShowing)
            Button {
                app?.goForward()
            } label: {
                Text(.commandForward)
            }
            .keyboardShortcut("]")
            .disabled(app?.canGoForward != true || !isOneSongShowing)
            Divider()
            Button {
                app?.section = .map
                app?.isGoToSongPresented = true
            } label: {
                Text(.commandGoToSong)
            }
            .keyboardShortcut("k")
            .disabled(app == nil || !hasLibrary)
        }

        CommandMenu(Text(.menuSong)) {
            Button {
                if let song = commandSong {
                    player.toggle(song)
                } else {
                    player.toggleCurrent()
                }
            } label: {
                Text(menuPlayLabel)
            }
            .keyboardShortcut(.space, modifiers: [])
            // Off while a text field has focus, so Space types a space, and while the import sheet is up,
            // so Space presses its focused button. Off while Booth is up: Booth never makes sound.
            .disabled(booth.isShowing || !plainKeysAllowed || !(commandSong.map(player.canPlay) ?? player.isLoaded))
            Button {
                if let id = commandSong?.id { app?.showOnMap(id) }
            } label: {
                Text(.commandShowOnMap)
            }
            .keyboardShortcut("l")
            .disabled(commandSong == nil)
            Button {
                app?.findPath(from: commandSong?.id)
            } label: {
                Text(.commandFindPath)
            }
            .keyboardShortcut("p", modifiers: [.command, .option])
            .disabled(app == nil || !hasLibrary)
            Button {
                if let url = commandSong?.appleMusicURL { open(url) }
            } label: {
                Text(.commandOpenInAppleMusic)
            }
            .disabled(commandSong?.appleMusicURL == nil)
            Divider()
            songAddCommands
            // Read File Again or Locate File…, only while the song's music file needs it
            // (docs/design/analyzer-states.md, 7 and 10).
            if let song = commandSong, FileActions.available(for: song, files: fileReading) != nil {
                Divider()
                SongFileMenuItem(song: song, files: fileReading, library: library, app: app)
            }
        }

        CommandMenu(Text(.menuTransition)) {
            transitionCommands
        }

        CommandMenu(Text(.menuSet)) {
            setCommands
        }
    }

    // MARK: - Song

    @ViewBuilder
    private var songAddCommands: some View {
        let songID = commandSong?.id
        let canPick = canEdit && plainKeysAllowed && songID != nil && app?.pickerIntent == nil
        Button {
            if let songID { app?.requestPicker(.next(from: songID)) }
        } label: {
            Text(.commandAddNext)
        }
        .keyboardShortcut("n", modifiers: [])
        .disabled(!canPick)
        Button {
            if let songID { app?.requestPicker(.before(to: songID)) }
        } label: {
            Text(.commandAddBefore)
        }
        .keyboardShortcut("n", modifiers: .shift)
        .disabled(!canPick)
        Menu {
            Button {
                // A new set, so the free plan's one set may be taken (the plans sheet comes up instead).
                if let songID, app?.allows(.newSet) == true { actions?.newSet(kind: .set, songIDs: [songID]) }
            } label: {
                Label { Text(.commandNewSet) } icon: { Image(systemName: "plus") }
            }
            Divider()
            // Newest change first, as the Sets list orders them.
            ForEach(library.setlists) { setlist in
                Button {
                    if let songID { actions?.addSongs([songID], toSet: setlist.id) }
                } label: {
                    Label { Text(verbatim: setlist.name) } icon: { Image(systemName: setlist.kind.systemImage) }
                }
            }
        } label: {
            Text(.commandAddToSet)
        }
        .disabled(!canEdit || songID == nil)
    }

    // MARK: - Transition

    @ViewBuilder
    private var transitionCommands: some View {
        let transition = currentTransition
        let id = transition?.id
        let actions = actions
        let canChange = canEdit && transition != nil
        Menu {
            ForEach(Rating.range, id: \.self) { value in
                Toggle(isOn: Binding(
                    get: { transition?.rating.value == value },
                    set: { isOn in if isOn, let id { actions?.setRating(value, for: id) } }
                )) {
                    if value == 0 { Text(.commandRatingNone) } else { Text(.commandRatingOfFive(value)) }
                }
                .keyboardShortcut(KeyEquivalent(Character(String(value))), modifiers: [])
                .disabled(!canChange || !plainKeysAllowed)
            }
        } label: {
            Text(.commandRating)
        }
        .disabled(!canChange)
        Menu {
            ForEach(TransitionStatus.allCases, id: \.self) { status in
                Toggle(isOn: Binding(
                    get: { transition?.status == status },
                    set: { isOn in if isOn, let id { actions?.setStatus(status, for: id) } }
                )) {
                    Text(status.title)
                }
            }
        } label: {
            Text(.commandStatus)
        }
        .disabled(!canChange)
        Menu {
            ForEach(Technique.menuOrder, id: \.self) { technique in
                Toggle(isOn: Binding(
                    get: { transition.map { $0.technique == technique } ?? false },
                    set: { isOn in if isOn, let id { actions?.setTechnique(technique, for: id) } }
                )) {
                    Text(Technique.title(technique))
                }
            }
        } label: {
            Text(.commandTechnique)
        }
        .disabled(!canChange)
        Button {
            if let transition { actions?.setStarred(!transition.starred, for: transition.id) }
        } label: {
            Text(transition?.starred == true ? .commandUnstar : .commandStar)
        }
        .disabled(!canChange)
        #if os(macOS)
        // Not while the sample shows: a sample is never sent anywhere as someone's own.
        if !sampleSky.isShowing {
            Divider()
            shareAsImage(transition)
        }
        #endif
        Divider()
        // ⌘⌫ deletes without asking (call 5); the editor's button asks. Off while a text field has focus,
        // where ⌘⌫ deletes to the start of the line.
        Button {
            guard let id else { return }
            actions?.deleteTransition(id)
            app?.closeTransition(id)
        } label: {
            Text(.commandDeleteTransition)
        }
        .keyboardShortcut(.delete, modifiers: .command)
        .disabled(!canChange || !plainKeysAllowed)
    }

    #if os(macOS)
    /// Share as Image (docs/design/pair-card.md, 3; a ShareLink in a menu draws as a submenu, so no ellipsis): the pair card for the transition, free. A menu can't wait
    /// for a sky, so it renders when the share sheet asks for the file.
    @ViewBuilder
    private func shareAsImage(_ transition: StarhopCore.Transition?) -> some View {
        if let transition, let card = PairCard.make(transition, in: library) {
            let file = PairCardFile(card: card, library: library, locale: .current)
            ShareLink(item: file, message: file.message, preview: file.preview) {
                Text(.pairCardShare)
            }
        } else {
            Button {} label: { Text(.pairCardShare) }
                .disabled(true)
        }
    }
    #endif

    // MARK: - Set

    @ViewBuilder
    private var setCommands: some View {
        let set = currentSet
        let slot = selectedSlot
        let isChain = set?.kind == .chain
        let onPage = canEdit && set != nil
        Button {
            if let set { app?.requestPicker(.addToSet(setID: set.id)) }
        } label: {
            Text(.commandAddSongs)
        }
        .disabled(!onPage || app?.pickerIntent != nil)
        Divider()
        Button {
            if let slot { actions?.moveSong(itemID: slot.itemID, inSet: slot.setID, by: -1) }
        } label: {
            Text(.commandMoveUp)
        }
        .keyboardShortcut(.upArrow, modifiers: [.command, .option])
        .disabled(!onPage || (slot?.index ?? 0) == 0)
        Button {
            if let slot { actions?.moveSong(itemID: slot.itemID, inSet: slot.setID, by: 1) }
        } label: {
            Text(.commandMoveDown)
        }
        .keyboardShortcut(.downArrow, modifiers: [.command, .option])
        .disabled(!onPage || slot.map { $0.index >= $0.count - 1 } ?? true)
        Button {
            guard let slot else { return }
            actions?.removeSong(itemID: slot.itemID, fromSet: slot.setID)
            app?.selectedSetItemID = nil
        } label: {
            Text(isChain ? .commandRemoveFromChain : .commandRemoveFromSet)
        }
        .disabled(!onPage || slot == nil)
        Divider()
        Button {
            if let set { app?.requestRenameSet(set.id) }
        } label: {
            Text(.commandRename)
        }
        .disabled(!onPage)
        Button {
            // Opens the copy, as the page's own Duplicate does.
            if let set, let actions { app?.duplicateSet(set.id, using: actions) }
        } label: {
            Text(.commandDuplicate)
        }
        .disabled(!onPage)
        Button {
            if let set { app?.requestDeleteSet(set.id) }
        } label: {
            Text(isChain ? .commandDeleteChain : .commandDeleteSet)
        }
        .disabled(!onPage)
    }

    // MARK: - Helpers

    private var isPlayingCommandSong: Bool {
        guard let song = commandSong else { return player.state.songID.map(player.isPlaying) ?? false }
        return player.isPlaying(song.id)
    }

    /// "Play Preview", or "Play" when the whole song plays (Apple Music subscribers); "Pause" to match.
    private var menuPlayLabel: LocalizedStringResource {
        guard let song = commandSong ?? player.song else {
            return isPlayingCommandSong ? .commandPausePreview : .commandPlayPreview
        }
        return player.toggleLabel(for: song, playing: isPlayingCommandSong)
    }

    private func open(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }
}

// MARK: - Names

extension TransitionStatus {
    /// Its name in menus and pickers: Idea, Heard, Tested, Played (the approved words).
    var title: LocalizedStringResource {
        switch self {
        case .idea: .mapStatusIdea
        case .heard: .mapStatusHeard
        case .tested: .mapStatusTested
        case .played: .mapStatusPlayed
        }
    }
}

extension Technique {
    /// The Technique menu's order (docs/design/m1-screens.md, Transition): None first, then the web's.
    static let menuOrder: [Technique?] = [nil] + allCases

    /// A technique's name in menus and pickers; nil is "None".
    static func title(_ technique: Technique?) -> LocalizedStringResource {
        switch technique {
        case nil: .commandTechniqueNone
        case .blend: .commandTechniqueBlend
        case .cut: .commandTechniqueCut
        case .echo: .commandTechniqueEcho
        case .filter: .commandTechniqueFilter
        case .loop: .commandTechniqueLoop
        case .drop: .commandTechniqueDrop
        case .acapella: .commandTechniqueAcapella
        case .spinback: .commandTechniqueSpinback
        }
    }
}
