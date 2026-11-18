import SwiftUI
import WidgetKit

/// Jot a Transition from anywhere (docs/plans/sprint-2026-11-17.md, item D): hear a song, think of the one
/// it goes into, and be typing faster than opening Notes. The order here is the order in the galleries.
@main
struct StarhopWidgets: WidgetBundle {
    var body: some Widget {
        JotControl()
        #if os(iOS)
        JotLockScreenWidget()
        #endif
        #if os(iOS)
        BoothLiveActivityWidget()
        #endif
    }
}

/// Star gold, the app's `starGold` (#F7B83D): Jot is the primary action, and gold means the primary action
/// (docs/design/art-bar.md, rule 5). The extension has no asset catalog, so it's spelled out here.
extension Color {
    static let jotGold = Color(red: 0xF7 / 255, green: 0xB8 / 255, blue: 0x3D / 255)
}
