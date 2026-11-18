#if os(iOS)
import AppIntents

/// Listen from outside the app (docs/design/listen.md, the Listen control): the Listen control in Control
/// Center, on the Lock Screen's corners and on the Action button, on iPhone and iPad. Starhop opens what
/// `starhop://listen` opens: Jot with From already listening.
///
/// The app and the widget extension both compile this file, as they do `JotTransitionIntent`: Apple opens
/// the app from a control only when the control's intent is in both. The app's copy hands the link to the
/// first window to look (`LinkRequests`), so the control and the link can't drift apart; the extension's
/// copy never runs.
struct OpenListenIntent: AppIntent {
    static let title = LocalizedStringResource("listen.control")
    static let description = IntentDescription(LocalizedStringResource("listen.control.description"))
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !STARHOP_WIDGETS
        LinkRequests.shared.request(.listen)
        #endif
        return .result()
    }
}
#endif
