import AppIntents

/// Jot a Transition from outside the app (docs/design/navigation.md, Capture outside the app): Siri,
/// Spotlight, the Shortcuts app, the iPhone's Action button and the Control Center control all run this,
/// and Starhop opens on Jot.
///
/// The app and the widget extension both compile this file. Apple opens the app from a control only when
/// the control's intent is in both, and an intent that opens the app runs in the app, where it asks the
/// first window to look for a jot (`JotRequests`). The extension's copy never runs: it's there for the
/// control to name.
struct JotTransitionIntent: AppIntent {
    static let title = LocalizedStringResource("jot.title")
    static let description = IntentDescription(LocalizedStringResource("jot.intentDescription"))
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !STARHOP_WIDGETS
        JotRequests.shared.request()
        #endif
        return .result()
    }
}
