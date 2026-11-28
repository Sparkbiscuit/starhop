import SwiftUI

/// Where a window's Song Picker opens (docs/design/m1-screens.md, Adding a transition). `RootView` applies
/// it once, inside the environment, so the picker sees the window's `AppModel`, `LibraryActions` and the
/// library.
///
/// It turns `AppModel.pickerIntent` into a `SongPickerRequest` and presents it with `.songPicker(_:)` for as
/// long as the intent is set; the sheet closing (Cancel, Done, a pick that closes it, a swipe) clears the
/// intent with `dismissPicker()`:
/// - `.next(from:)` and `.before(to:)`: a pick saves the transition (`LibraryActions.addTransition`, which
///   hands back the one already saved for a pair that is) and opens it. On iPhone the sheet pushes the
///   editor in place (`TransitionEditor.Layout.pushed`); on iPad and the Mac it closes, the new line draws
///   on in the map behind and the inspector shows the transition (`AppModel.editTransition`).
/// - `.addToSet(setID:)`: each tap appends the song (`LibraryActions.addSongs(_:toSet:)`) and the sheet
///   stays until Done.
struct PickerHost: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(LibraryActions.self) private var actions
    /// The request on screen. Made once per intent, since a request's identity is what the sheet follows.
    @State private var request: SongPickerRequest?

    func body(content: Content) -> some View {
        content
            .songPicker($request)
            .onChange(of: app.pickerIntent, initial: true) { _, intent in
                request = intent.map(makeRequest)
            }
            // The sheet went away on its own: the intent goes with it, so the next N opens a new one.
            .onChange(of: request?.id) { _, id in
                if id == nil, app.pickerIntent != nil { app.dismissPicker() }
            }
    }

    private func makeRequest(for intent: AppModel.PickerIntent) -> SongPickerRequest {
        // The request outlives this update, so it holds the window's models themselves.
        let app = app
        let actions = actions
        switch intent {
        case let .next(from):
            return SongPickerRequest(.next(from: from), destination: Self.pushedEditor) { picked in
                Self.saveAndOpen(from: from, to: picked, app: app, actions: actions)
            }
        case let .before(to):
            return SongPickerRequest(.before(to: to), destination: Self.pushedEditor) { picked in
                Self.saveAndOpen(from: picked, to: to, app: app, actions: actions)
            }
        case let .addToSet(setID):
            return SongPickerRequest(.addToSet(setID: setID)) { picked in
                actions.addSongs([picked], toSet: setID)
            }
        }
    }

    /// iPhone: what the sheet pushes after a pick, the editor with no bar of its own (the picker brings
    /// Done). The picker only uses it on iPhone, whichever size class the window is by then.
    private static let pushedEditor: @MainActor (_ transitionID: String) -> AnyView = { transitionID in
        AnyView(TransitionEditor(id: transitionID, layout: .pushed))
    }

    /// A pick in `.next` or `.before`: the transition is saved (or found, when the pair already is one).
    /// Where the sheet closes it opens in the inspector; on iPhone the picker pushes it in place instead.
    @MainActor
    private static func saveAndOpen(from: String, to: String, app: AppModel, actions: LibraryActions) {
        // Asked as the picker opened (`AppModel.requestPicker`), and again here, for the pair picked.
        guard app.proGate.allowsTransition(from: from, to: to),
              let transition = actions.addTransition(from: from, to: to) else { return }
        if !app.isCompact { app.editTransition(transition.id) }
    }
}
