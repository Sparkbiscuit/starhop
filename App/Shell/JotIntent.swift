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
    /// The next jot taken starts From listening (the Home Screen's Listen quick action).
    private var listens = false

    func request(listening: Bool = false) {
        if listening { listens = true }
        pending += 1
    }

    /// Takes one request: nil when there's none, else whether it listens.
    func take() -> Bool? {
        guard pending > 0 else { return nil }
        pending -= 1
        defer { listens = false }
        return listens
    }
}
