#if os(iOS)
import AppIntents
#if !STARHOP_WIDGETS
import StarhopCore
#endif

/// Mixed In, pressed in Booth's Live Activity: the expanded Dynamic Island's gold button
/// (docs/design/booth-live-activity.md, Afternoon ruling). Up Next becomes Now on the night `nightID`, as
/// Booth's own Mixed In does, and the activity updates.
///
/// The app and the widget extension both compile this file. The system runs a `LiveActivityIntent` in the
/// app's process (launching it in the background if it isn't running), so the extension's copy never runs:
/// it's there for the button to name. Not in Shortcuts or Spotlight: it only means something on the night.
struct BoothMixInIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("booth.mixedIn")
    static let isDiscoverable = false

    /// The night whose activity drew the button (`BoothNight.id`): a press from an older night's activity
    /// does nothing.
    @Parameter(title: LocalizedStringResource("booth.title"))
    var nightID: String

    init() {}

    init(nightID: String) {
        self.nightID = nightID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !STARHOP_WIDGETS
        await BoothActivityPresses.perform(.mixIn, nightID: nightID)
        #endif
        return .result()
    }
}

/// Back, pressed in Booth's Live Activity: the last Mixed In taken back on the night `nightID`, as Booth's
/// own Back does. Shown only when there's a Mixed In to take back.
struct BoothBackIntent: LiveActivityIntent {
    static let title = LocalizedStringResource("booth.back")
    static let isDiscoverable = false

    @Parameter(title: LocalizedStringResource("booth.title"))
    var nightID: String

    init() {}

    init(nightID: String) {
        self.nightID = nightID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !STARHOP_WIDGETS
        await BoothActivityPresses.perform(.back, nightID: nightID)
        #endif
        return .result()
    }
}
#endif
