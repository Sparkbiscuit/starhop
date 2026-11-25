import StarhopCore
import SwiftUI

/// The technique row (docs/design/m1-screens.md, Transition, 3): "Technique" and, trailing, a menu with
/// None, Blend, Cut, Echo Out, Filter, Loop, Drop Swap, Acapella and Spinback (`Technique.menuOrder`). The
/// words are the Transition menu's (`Technique.title`). A choice is saved at once, as one undo step.
struct TechniquePicker: View {
    let technique: Technique?
    let onChange: @MainActor (Technique?) -> Void

    var body: some View {
        Picker(selection: Binding(get: { technique }, set: onChange)) {
            ForEach(Technique.menuOrder, id: \.self) { option in
                Text(Technique.title(option)).tag(option)
            }
        } label: {
            Text(.commandTechnique)
        }
        .pickerStyle(.menu)
        .accessibilityIdentifier("transition.technique")
    }
}

/// The status control (docs/design/m1-screens.md, Transition, 3): a segmented control, Idea, Heard, Tested,
/// Played, the full width of the row. At accessibility sizes four segments don't fit, so it's a menu row,
/// like Technique. A choice is saved at once, as one undo step.
struct StatusPicker: View {
    let status: TransitionStatus
    let onChange: @MainActor (TransitionStatus) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        #if os(macOS)
        // The night's own segments, not the person's system accent (`NightSegmented`).
        NightSegmented(
            options: TransitionStatus.allCases.map { (value: $0, title: Text($0.title)) },
            selection: Binding(get: { status }, set: onChange),
            label: Text(.commandStatus)
        )
        .accessibilityIdentifier("transition.status")
        #else
        Picker(selection: Binding(get: { status }, set: onChange)) {
            ForEach(TransitionStatus.allCases, id: \.self) { option in
                Text(option.title).tag(option)
            }
        } label: {
            Text(.commandStatus)
        }
        .modifier(StatusPickerStyle(isLarge: dynamicTypeSize.isAccessibilitySize))
        .accessibilityIdentifier("transition.status")
        #endif
    }
}

private struct StatusPickerStyle: ViewModifier {
    let isLarge: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isLarge {
            content.pickerStyle(.menu)
        } else {
            content
                .pickerStyle(.segmented)
                .labelsHidden()
        }
    }
}
