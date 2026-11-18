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
    /// Booth's Back, while Booth is the key window or cover: ⌘Z takes back the last Mixed In there, never
    /// the library's last edit (the Edit menu's Undo would otherwise win over Booth's own shortcut).
    @Entry var boothBack: BoothBackAction?
}

/// Back in Booth, for the Edit menu's ⌘Z.
struct BoothBackAction {
    let canGoBack: Bool
    let perform: @MainActor () -> Void
}

/// Show in Tree for the ringed star: it takes the focus and the tree comes back round it, as a tap on the
/// star does (`MapScreen.showInTree`).
struct NetworkShowInTree {
    let songID: String
    let perform: @MainActor () -> Void
}

/// The View menu's All Songs, a checked item that works in the Star Map, the arrangement pair and Tidy Up
/// (docs/design/m1-network.md, Keyboard and menus). On the Mac, and on iPad with a keyboard. They act on the
/// key window's Map, so they're off while another section shows, as Zoom and Fit are. Flying between the
/// tree and the sky is in Go (Show Tree ⌘↓, Show Star Map ⌘↑, `StarhopCommands`): View ▸ Star Map is the
/// place, and "Star Map" twice in one menu read as a mistake (desk 2026-11-17-whole-app, Mac addendum d).
struct NetworkCommands: Commands {
    @FocusedValue(\.mapMode) private var mode
    @FocusedValue(\.networkShow) private var show
    @FocusedValue(\.starMapArrangement) private var arrangement
    @FocusedValue(\.starMapTidyUp) private var tidyUp

    var body: some Commands {
        CommandGroup(before: .sidebar) {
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
    private var allSongs: Binding<Bool> {
        Binding(
            get: { show?.wrappedValue == .all },
            set: { show?.wrappedValue = $0 ? .all : .linked }
        )
    }
}
