import SwiftUI

/// Where a window's Song Picker opens (docs/design/m1-screens.md, Adding a transition). `RootView` applies
/// it once, inside the environment, so the picker sees the window's `AppModel`, `LibraryActions` and the
/// library.
///
/// Packet D fills it in: present packet F's `SongPicker` while `AppModel.pickerIntent` is set (a sheet
/// bound to it, cleared with `dismissPicker()`), mapping each intent to the picker's mode:
/// - `.next(from:)`: a pick calls `LibraryActions.addTransition(from:to:)`, then `AppModel.editTransition`.
/// - `.before(to:)`: the same the other way round.
/// - `.addToSet(setID:)`: a pick calls `LibraryActions.addSongs(_:toSet:)`; the sheet stays until Done.
///
/// Until then it leaves the content as it is.
struct PickerHost: ViewModifier {
    func body(content: Content) -> some View {
        content
    }
}
