import SwiftUI

/// What asks the Song Picker to open (docs/design/m1-screens.md, Adding a transition: the Song Picker): the
/// mode, which songs to leave out, and what to do with a pick. The picker only reads: `onPick` does the
/// saving, so whoever opens it decides what a pick means (an undoable edit, a new line on the map).
///
/// A caller holds one `SongPickerRequest?` and presents it with `.songPicker(_:)`:
///
/// ```swift
/// @State private var pickerRequest: SongPickerRequest?
///
/// content.songPicker($pickerRequest)
///
/// pickerRequest = SongPickerRequest(.next(from: song.id)) { pickedID in
///     // saves the transition from song to pickedID
/// }
/// ```
///
/// Attach `.songPicker` inside the scope that injects `LibraryModel`, `AppModel` and `PreviewPlayer`, as the
/// picker reads all three from the environment and a sheet only sees what's above the view that presents it.
struct SongPickerRequest: Identifiable {
    enum Mode: Hashable, Sendable {
        /// A song after this one: "After Wasted".
        case next(from: String)
        /// A song leading into this one: "Before Wasted".
        case before(to: String)
        /// Songs for a set or chain, which stays open until Done: "Add to Friday Late".
        case addToSet(setID: String)
    }

    /// A new ID for every request, so asking again while a picker is open opens a fresh one.
    let id = UUID()
    let mode: Mode
    /// Songs the picker doesn't list. The song in question is always left out, whatever this says. Songs
    /// already in a set aren't excluded in `.addToSet`: they show checked.
    var excluded: Set<String>
    /// What a pick does, called on the main actor with the picked song's ID.
    ///
    /// - `.next` and `.before`: called once, after which the picker closes (or, with `destination`,
    ///   pushes it). It's called for a pair that's already saved too, which the picker marks "Saved": make
    ///   the transition if it isn't there and open it, as `LibraryEditor.addTransition` does.
    /// - `.addToSet`: called once for each song the user taps, as they tap it, with the sheet still open.
    ///   A song that's already in the set (or was tapped already) never calls it.
    var onPick: @MainActor (String) -> Void
    /// iPhone, `.next` and `.before` only: what the sheet pushes in place after the pick, given the ID of
    /// the transition it made or found, the transition editor. The picker hides the back button and adds
    /// a Done button that closes the sheet, so what it returns shouldn't bring its own. Nil closes the sheet
    /// instead, as on iPad and the Mac, where the caller opens the inspector from `onPick`.
    var destination: (@MainActor (_ transitionID: String) -> AnyView)?

    init(
        _ mode: Mode,
        excluding excluded: Set<String> = [],
        destination: (@MainActor (_ transitionID: String) -> AnyView)? = nil,
        onPick: @escaping @MainActor (String) -> Void
    ) {
        self.mode = mode
        self.excluded = excluded
        self.destination = destination
        self.onPick = onPick
    }

    /// The song the picker is about: the one a new transition goes after or before. Nil for a set, whose
    /// reference song is its last.
    var songID: String? {
        switch mode {
        case let .next(from): from
        case let .before(to): to
        case .addToSet: nil
        }
    }

    var isAddingToSet: Bool {
        if case .addToSet = mode { true } else { false }
    }
}

extension View {
    /// Presents the Song Picker for `request` (and clears it when the picker closes): a sheet on every
    /// device. On iPhone it's the `.large` detent with its own navigation bar; on iPad a form sheet; on
    /// the Mac a 480×560 sheet with the search field focused. See `SongPickerRequest` for where to attach it.
    func songPicker(_ request: Binding<SongPickerRequest?>) -> some View {
        sheet(item: request) { request in
            SongPicker(request: request)
                #if os(iOS)
                .presentationDetents([.large])
                .presentationSizing(.form)
                #endif
                // A pick that saves a transition asks the free plan, over the picker.
                .presentsPlans()
        }
    }
}
