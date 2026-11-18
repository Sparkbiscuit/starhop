import StarhopCore
import SwiftUI

/// What the Map shows underneath: a song's tree, or the whole library as a star chart (the sky). Remembered
/// per window (`@SceneStorage` in `MapScreen`). People never see this pair: they see the three views,
/// `MapViewKind`, which put it together with the sky's arrangement.
enum MapMode: String, Sendable, Hashable, CaseIterable {
    case tree
    case network
}

/// The Star Map's three views, far to near (docs/design/usability-1.md, 1): one map seen three ways, as
/// Photos has Years, Months and Days. One segmented control switches them, with text labels, in the iPhone's
/// bottom glass and the iPad and Mac toolbar's principal place; the View menu has them as a checked set on
/// ⌥⌘1 to ⌥⌘3.
enum MapViewKind: String, Sendable, Hashable, CaseIterable, Identifiable {
    /// Every song, placed by key around the wheel (the sky's Wheel).
    case keys
    /// Every song, placed near what it mixes with (the sky's Constellations).
    case links
    /// The selected song with what comes before and after (the tree).
    case oneSong

    var id: Self { self }

    /// Its name in the control and the View menu: one string each, so a rename is a one-line change.
    var title: LocalizedStringResource {
        switch self {
        case .keys: .starMapWheel
        case .links: .starMapConstellations
        case .oneSong: .starMapOneSong
        }
    }

    /// The View menu's shortcut: ⌥⌘1 to ⌥⌘3 (⌘1 to ⌘5 are the places).
    var shortcut: KeyEquivalent {
        switch self {
        case .keys: "1"
        case .links: "2"
        case .oneSong: "3"
        }
    }

    /// The sky's arrangement for this view; nil for One Song.
    var arrangement: NetworkArrangement? {
        switch self {
        case .keys: .wheel
        case .links: .constellations
        case .oneSong: nil
        }
    }

    init(mode: MapMode, arrangement: NetworkArrangement) {
        self = mode == .tree ? .oneSong : (arrangement == .wheel ? .keys : .links)
    }

    /// `-StarhopMapMode` (Debug): the three views' names, and the old `tree` and `network`; `network` leaves
    /// the sky's arrangement as it was (nil).
    static func debugValue(_ text: String) -> (mode: MapMode, arrangement: NetworkArrangement?)? {
        switch text.lowercased() {
        case "tree", "onesong", "one-song", "one song": (.tree, nil)
        case "network", "sky": (.network, nil)
        case "keys", "wheel": (.network, .wheel)
        case "links", "constellations": (.network, .constellations)
        default: nil
        }
    }
}

extension FocusedValues {
    /// The window's Star Map view (Keys, Links or One Song), while its Map is on screen.
    @Entry var mapView: Binding<MapViewKind>?
    /// The window's Network Show (Linked Songs or All Songs), while its Map is on screen.
    @Entry var networkShow: Binding<NetworkShow>?
    /// Booth's Back, while Booth is the key window or cover: ⌘Z takes back the last Mixed In there, never
    /// the library's last edit (the Edit menu's Undo would otherwise win over Booth's own shortcut).
    @Entry var boothBack: BoothBackAction?
}

/// Back in Booth, for the Edit menu's ⌘Z.
struct BoothBackAction {
    let canGoBack: Bool
    let perform: @MainActor () -> Void
}

/// The View menu's Star Map items (docs/design/usability-1.md, 8), on the Mac and on iPad with a keyboard:
/// the three views as a checked set, Keys ⌥⌘1, Links ⌥⌘2 and One Song ⌥⌘3; Show Unlinked Songs, the same
/// checked item More has; and Tidy Up. They act on the key window's Map, so they're off while another
/// section shows, as Zoom and Fit are. ⌘↓ (One Song on the selected star) and ⌘↑ (back to the last sky
/// view) are the views' extra shortcuts, on the Map itself (`MapViewShortcuts`), since a menu item holds
/// only one.
struct NetworkCommands: Commands {
    @FocusedValue(\.mapView) private var view
    @FocusedValue(\.networkShow) private var show
    @FocusedValue(\.starMapTidyUp) private var tidyUp

    var body: some Commands {
        CommandGroup(before: .sidebar) {
            // Checked toggles rather than a Picker, so each carries its own shortcut; they check as a
            // picker's items do.
            ForEach(MapViewKind.allCases) { kind in
                Toggle(isOn: viewIs(kind)) {
                    Text(kind.title)
                }
                .keyboardShortcut(kind.shortcut, modifiers: [.command, .option])
                .disabled(view == nil)
            }
            Toggle(isOn: showsUnlinked) {
                Text(.starMapShowUnlinked)
            }
            .disabled(view == nil || view?.wrappedValue == .oneSong || show == nil)
            Button {
                tidyUp?.perform()
            } label: {
                Text(.starMapTidyUp)
            }
            .disabled(tidyUp == nil || view?.wrappedValue != .links)
            Divider()
        }
    }

    /// Checked when the window's Star Map shows `target`; choosing it goes there (choosing the checked one
    /// again keeps it).
    private func viewIs(_ target: MapViewKind) -> Binding<Bool> {
        Binding(
            get: { view?.wrappedValue == target },
            set: { _ in view?.wrappedValue = target }
        )
    }

    /// Show Unlinked Songs: the sky's All Songs, as a checked item.
    private var showsUnlinked: Binding<Bool> {
        Binding(
            get: { show?.wrappedValue == .all },
            set: { show?.wrappedValue = $0 ? .all : .linked }
        )
    }
}
