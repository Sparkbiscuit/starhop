import StarhopCore
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The menu bar (docs/design/m0-screens.md, Keyboard and menus), on the Mac and on iPad with a keyboard.
/// Each command acts on the key window's `AppModel`. The Map and Library screens fill in what's theirs
/// (zoom, fit, find) through `AppModel`. On iPad and iPhone, Open Backup… and Find… come from
/// `StarhopAppDelegate` instead: UIKit's own Open... and Find hold ⌘O and ⌘F there, and throw these out.
struct StarhopCommands: Commands {
    let library: LibraryModel
    let player: PreviewPlayer

    @FocusedValue(AppModel.self) private var app
    @FocusedValue(ImportModel.self) private var importer

    private var hasLibrary: Bool { !library.isEmpty }

    /// The map's zoom and Fit work while the map is on screen with a library.
    private var isMapShowing: Bool { app?.section == .map && hasLibrary }

    private var commandSong: Song? {
        app?.commandSongID.flatMap { library.song($0) }
    }

    var body: some Commands {
        #if os(macOS)
        CommandGroup(after: .newItem) {
            Button {
                importer?.presentImporter()
            } label: {
                Text(.commandOpenBackup)
            }
            .keyboardShortcut("o")
            .disabled(importer == nil || importer?.isBusy == true)
        }

        CommandGroup(after: .textEditing) {
            Button {
                app?.find()
            } label: {
                Text(.commandFind)
            }
            .keyboardShortcut("f")
            .disabled(app == nil || !hasLibrary || app?.canFind != true)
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
                .disabled(app == nil || (app?.isCompact == true && !section.isCompactTab))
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
        }

        CommandMenu(Text(.menuGo)) {
            Button {
                app?.goBack()
            } label: {
                Text(.commandBack)
            }
            .keyboardShortcut("[")
            .disabled(app?.canGoBack != true)
            Button {
                app?.goForward()
            } label: {
                Text(.commandForward)
            }
            .keyboardShortcut("]")
            .disabled(app?.canGoForward != true)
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
                Text(isPlayingCommandSong ? .commandPausePreview : .commandPlayPreview)
            }
            .keyboardShortcut(.space, modifiers: [])
            // Off while a text field has focus, so Space types a space, and while the import sheet is up,
            // so Space presses its focused button.
            .disabled(app?.isEditingText == true || importer?.isSheetPresented == true
                || !(commandSong?.hasPreview ?? player.isLoaded))
            Button {
                if let id = commandSong?.id { app?.showOnMap(id) }
            } label: {
                Text(.commandShowOnMap)
            }
            .keyboardShortcut("l")
            .disabled(commandSong == nil)
            Button {
                if let url = commandSong?.appleMusicURL { open(url) }
            } label: {
                Text(.commandOpenInAppleMusic)
            }
            .disabled(commandSong?.appleMusicURL == nil)
        }

        CommandMenu(Text(.menuTransition)) {
            Button {
                app?.requestNewTransition()
            } label: {
                Text(.commandNewTransition)
            }
            .keyboardShortcut("n", modifiers: [])
            // Off while a text field has focus, so N types an n, and while the import sheet is up.
            .disabled(app?.isEditingText == true || importer?.isSheetPresented == true || commandSong == nil)
        }

        CommandMenu(Text(.menuSet)) {
            Button {
                app?.newSet(kind: .set, in: library)
            } label: {
                Text(.commandNewSet)
            }
            .disabled(app == nil || library.phase != .ready)
            Button {
                app?.newSet(kind: .chain, in: library)
            } label: {
                Text(.commandNewChain)
            }
            .disabled(app == nil || library.phase != .ready)
        }
    }

    private var isPlayingCommandSong: Bool {
        guard let song = commandSong else { return player.state.songID.map(player.isPlaying) ?? false }
        return player.isPlaying(song.id)
    }

    @MainActor
    private func open(_ url: URL) {
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }
}
