import SwiftUI
import WidgetKit

/// Jot a Transition from anywhere (docs/plans/sprint-2026-11-17.md, item D): hear a song, think of the one
/// it goes into, and be typing faster than opening Notes. Then Listen and Booth beside it, the Home Screen's
/// doors (Jot, Booth and the Star Map) and Try Next (docs/design/widgets.md). The order here is the order in
/// the galleries.
@main
struct StarhopWidgets: WidgetBundle {
    var body: some Widget {
        JotControl()
        #if os(iOS)
        ListenControl()
        #endif
        BoothControl()
        JotHomeScreenWidget()
        StarhopHomeScreenWidget()
        TryNextWidget()
        #if os(iOS)
        JotLockScreenWidget()
        #endif
        #if os(iOS)
        BoothLiveActivityWidget()
        #endif
    }
}
