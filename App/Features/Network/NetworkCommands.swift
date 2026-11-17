import StarhopCore
import SwiftUI

/// What the Map shows (docs/design/m1-network.md, The switch): the tree around the focus song, or the
/// whole library as a star chart. Remembered per window (`@SceneStorage` in `MapScreen`); a new window
/// opens in Tree.
enum MapMode: String, Sendable, Hashable, CaseIterable {
    case tree
    case network

    /// The other one: what the iPhone's switch shows and goes to.
    var other: MapMode { self == .tree ? .network : .tree }
}

extension FocusedValues {
    /// The window's Tree or Network, while its Map is on screen.
    @Entry var mapMode: Binding<MapMode>?
    /// The window's Network Show (Linked Songs or All Songs), while its Map is on screen.
    @Entry var networkShow: Binding<NetworkShow>?
    /// Song > Show in Tree (Return): while the window's Network shows a ringed star.
    @Entry var networkShowInTree: NetworkShowInTree?
}

/// Show in Tree for the ringed star: it takes the focus and the tree comes back round it, as a tap on the
/// star does (`MapScreen.showInTree`).
struct NetworkShowInTree {
    let songID: String
    let perform: @MainActor () -> Void
}

/// The View menu's Tree (⌥⌘1) and Network (⌥⌘2), a checked pair, and All Songs, a checked item that works
/// in Network (docs/design/m1-network.md, Keyboard and menus). On the Mac, and on iPad with a keyboard.
/// They act on the key window's Map, so they're off while another section shows, as Zoom and Fit are.
struct NetworkCommands: Commands {
    @FocusedValue(\.mapMode) private var mode
    @FocusedValue(\.networkShow) private var show
    @FocusedValue(\.starMapArrangement) private var arrangement
    @FocusedValue(\.starMapTidyUp) private var tidyUp

    var body: some Commands {
        CommandGroup(before: .sidebar) {
            Toggle(isOn: modeIs(.tree)) {
                Text(.networkViewTree)
            }
            .keyboardShortcut("1", modifiers: [.command, .option])
            .disabled(mode == nil)
            Toggle(isOn: modeIs(.network)) {
                Text(.networkViewNetwork)
            }
            .keyboardShortcut("2", modifiers: [.command, .option])
            .disabled(mode == nil)
            Toggle(isOn: allSongs) {
                Text(.networkShowAll)
            }
            .disabled(mode?.wrappedValue != .network || show == nil)
            // The Star Map's arrangement (docs/design/star-map.md), a checked pair, and Tidy Up.
            Toggle(isOn: arrangementIs(.wheel)) {
                Text(.starmapArrangementWheel)
            }
            .disabled(arrangement == nil)
            Toggle(isOn: arrangementIs(.constellations)) {
                Text(.starmapArrangementConstellations)
            }
            .disabled(arrangement == nil)
            Button {
                tidyUp?.perform()
            } label: {
                Text(.starmapTidy)
            }
            .disabled(tidyUp == nil || arrangement?.wrappedValue != .constellations)
            Divider()
        }
    }

    /// Checked when the window's Star Map is in `target`; choosing it morphs there.
    private func arrangementIs(_ target: NetworkArrangement) -> Binding<Bool> {
        Binding(
            get: { arrangement?.wrappedValue == target },
            set: { _ in arrangement?.wrappedValue = target }
        )
    }

    /// Checked when the window shows `target`; choosing it shows it (choosing the checked one again keeps it).
    private func modeIs(_ target: MapMode) -> Binding<Bool> {
        Binding(
            get: { mode?.wrappedValue == target },
            set: { _ in mode?.wrappedValue = target }
        )
    }

    private var allSongs: Binding<Bool> {
        Binding(
            get: { show?.wrappedValue == .all },
            set: { show?.wrappedValue = $0 ? .all : .linked }
        )
    }
}
