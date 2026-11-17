import AppIntents
import Observation

/// Jot a Transition from outside the app (docs/design/navigation.md, Capture outside the app): Siri,
/// Spotlight, the Shortcuts app and the iPhone's Action button all run this, and Starhop opens on Jot.
struct JotTransitionIntent: AppIntent {
    static let title = LocalizedStringResource("jot.title")
    static let description = IntentDescription(LocalizedStringResource("jot.intentDescription"))
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        JotRequests.shared.request()
        return .result()
    }
}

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

/// Jots asked for from outside a window (the intent, the Home Screen's quick action): the first window to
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
