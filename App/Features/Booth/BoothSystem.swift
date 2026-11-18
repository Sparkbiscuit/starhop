import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Keeps the screen awake while Booth is up (docs/design/booth.md, Screen and system): the idle timer off
/// on iOS, a display-sleep activity on the Mac. Each Booth on screen holds it, and when the last lets go
/// (End, the cover closing, the app leaving the foreground) the idle timer is put back as it was.
@MainActor
enum ScreenAwake {
    private static var holders = 0
    #if os(iOS)
    private static var wasDisabled = false
    #else
    private static var activity: NSObjectProtocol?
    #endif

    static func hold() {
        holders += 1
        guard holders == 1 else { return }
        #if os(iOS)
        wasDisabled = UIApplication.shared.isIdleTimerDisabled
        UIApplication.shared.isIdleTimerDisabled = true
        #else
        activity = ProcessInfo.processInfo.beginActivity(
            options: [.idleDisplaySleepDisabled, .userInitiated], reason: "Booth is showing"
        )
        #endif
    }

    static func release() {
        guard holders > 0 else { return }
        holders -= 1
        guard holders == 0 else { return }
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = wasDisabled
        #else
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
        #endif
    }
}

/// Holds `ScreenAwake` while the view is on screen and the app is in front.
struct KeepsScreenAwake: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @State private var isVisible = false
    @State private var isHolding = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                isVisible = true
                update()
            }
            .onDisappear {
                isVisible = false
                update()
            }
            .onChange(of: scenePhase) { update() }
    }

    private func update() {
        let hold = isVisible && scenePhase == .active
        guard hold != isHolding else { return }
        isHolding = hold
        if hold { ScreenAwake.hold() } else { ScreenAwake.release() }
    }
}

/// Booth's one haptic beyond the selection tick: `.success` on Mixed In (docs/design/booth.md). From
/// UIKit's generator, as `Haptics` does; the Mac has none.
@MainActor
enum BoothHaptics {
    static func success() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
}
