import SwiftUI

/// The transition's notes (docs/design/m1-screens.md, Transition, 5): a field of 3 to 10 lines, "Add a
/// note". What the user types is the user's own words, so it wraps.
///
/// It saves as it goes and makes one undo step of the whole run: a pause of 400ms in the typing saves a
/// draft (`LibraryActions.saveDraft`), and leaving the field, Return and the screen going away commit it
/// (`LibraryActions.commit`), so ⌘Z takes back everything typed since the field was entered. While the field
/// has focus it keeps its own text: the library's copy, a moment behind the typing, never overwrites it.
struct TransitionNotes: View {
    let transitionID: String
    /// What the library holds.
    let stored: String
    var focus: FocusState<TransitionField?>.Binding

    @Environment(LibraryActions.self) private var actions
    @State private var text: String
    @State private var pendingDraft: Task<Void, Never>?

    /// How long the typing pauses before a draft is saved.
    private static let draftDelay: Duration = .milliseconds(400)

    init(transitionID: String, stored: String, focus: FocusState<TransitionField?>.Binding) {
        self.transitionID = transitionID
        self.stored = stored
        self.focus = focus
        _text = State(initialValue: stored)
    }

    private var field: LibraryActions.EditableText { .notes(transitionID: transitionID) }

    var body: some View {
        TextField(text: $text, prompt: Text(.transitionNotesPlaceholder), axis: .vertical) {
            Text(.songSectionNotes)
        }
        .labelsHidden()
        .lineLimit(3...10)
        .focused(focus, equals: .notes)
        .onChange(of: text) { _, new in
            // Only what's typed here: the library's copy arriving doesn't start a save.
            if focus.wrappedValue == .notes { scheduleDraft(new) }
        }
        .onChange(of: stored) { _, new in
            if focus.wrappedValue != .notes { text = new }
        }
        .onChange(of: focus.wrappedValue == .notes) { wasFocused, isFocused in
            if wasFocused && !isFocused { commit() }
        }
        .onSubmit { commit() }
        .onDisappear { commit() }
        // A growing field drops its label: VoiceOver and Voice Control had only the placeholder.
        .accessibilityLabel(Text(.songSectionNotes))
        .accessibilityIdentifier("transition.notes")
    }

    private func scheduleDraft(_ draft: String) {
        pendingDraft?.cancel()
        pendingDraft = Task {
            try? await Task.sleep(for: Self.draftDelay)
            guard !Task.isCancelled else { return }
            actions.saveDraft(draft, in: field)
        }
    }

    /// Saves what's there as the end of the run: one undo step, however long the typing was.
    func commit() {
        pendingDraft?.cancel()
        pendingDraft = nil
        actions.commit(text, in: field)
    }
}
