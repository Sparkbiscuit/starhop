import AppIntents
import Observation

/// The shortcut the system offers without any setup.
struct StarhopShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: JotTransitionIntent(),
            phrases: ["Jot a transition in \(.applicationName)", "Jot in \(.applicationName)"],
            shortTitle: LocalizedStringResource("jot.title"),
            systemImageName: "square.and.pencil"
        )
    }
}

/// Jots asked for from outside a window (`JotTransitionIntent` in Widgets/Shared, so Siri, Shortcuts, the
/// Action button and the Control Center control; and the Home Screen's quick action): the first window to
/// look takes each one.
@MainActor @Observable
final class JotRequests {
    static let shared = JotRequests()
    private(set) var pending = 0

    func request() {
        pending += 1
    }

    func take() -> Bool {
        guard pending > 0 else { return false }
        pending -= 1
        return true
    }
}
