import AppIntents

/// Booth from outside the app (docs/design/widgets.md, a Booth control): the Booth control in Control
/// Center, on the Lock Screen's corners and on the Action button (iOS), and in Control Center and the menu
/// bar on the Mac; Shortcuts runs it too. Starhop opens on Booth, on the night in progress or its empty
/// state, as the Home Screen's quick action and `starhop://booth` do.
///
/// The app and the widget extension both compile this file, as they do `JotTransitionIntent`: Apple opens
/// the app from a control only when the control's intent is in both, and runs it in the app, where it asks
/// the first window to look for Booth (`BoothRequests`; on the Mac that window marks Booth as asked for and
/// opens the Booth window). The extension's copy never runs.
struct OpenBoothIntent: AppIntent {
    static let title = LocalizedStringResource("booth.title")
    static let description = IntentDescription(LocalizedStringResource("booth.intentDescription"))
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !STARHOP_WIDGETS
        BoothRequests.shared.request()
        #endif
        return .result()
    }
}
