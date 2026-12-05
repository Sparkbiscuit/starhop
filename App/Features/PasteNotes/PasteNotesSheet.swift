import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Paste Notes (docs/plans/sprint-2026-11-17.md; the web's Notes import): paste the rough notes he'd have
/// kept in Notes ("Ritual > Saving Up 🔥🔥🔥"), check what Starhop made of them, and import.
///
/// 1. **The notes.** A text box, Paste under it at the leading edge (the system's paste button, so there's no
///    permission banner, borderless with its glyph), a two-line reminder of the shorthand (`>` links, a line
///    starting with `>` carries on, `x`, `vs` and `/` make a mashup, each 🔥 rates the link), and Read Notes
///    in the confirm place: the word in `goldText` in the bar, as Save is in Jot (docs/design/desk/
///    2026-11-28-app-audit.md, 8). No pills side by side, no bar of buttons under the text.
/// 2. **The review.** Every line with what it matched: a library song, an Apple Music song (with its cover),
///    or "New song" as typed. Library songs come first, so lines naming songs he has don't wait on Apple
///    Music; the rest are matched three at a time ("Matching 3 of 12"). A line's menu changes it: the other
///    matches, Search…, Keep as Typed, Keep as an Idea, Skip. Under the lines, the transitions the notes
///    make (from, into, rating, notes) and the lines skipped as a title. Import saves it all as one undo
///    step. "Make a set from these songs" at the top makes a set of them too, in the order read (1.1.1).
/// 3. **The summary.** What came in, with Show on Star Map and Done; Open Set in Show on Star Map's place when a
///    set was made (1.1.1). No toast: the sheet says it.
///
/// It reads `AppleMusic`, `LibraryModel`, `LibraryActions` and `AppModel` from the environment; `onDone`
/// closes it. Present it with `.pasteNotesSheet(isPresented:)`.
///
/// - iPhone and iPad: a navigation stack in the sheet, the buttons in the bar (and over the bottom after the
///   notes page).
/// - Mac: a 520×640 sheet with its own header and footer, like Jot's.
struct PasteNotesSheet: View {
    let onDone: () -> Void

    init(onDone: @escaping () -> Void) {
        self.onDone = onDone
    }

    @Environment(AppleMusic.self) private var music
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(AppModel.self) private var app
    @Environment(\.proGate) private var proGate
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model = PasteNotesModel()
    /// The pages pushed over the text, last on top.
    @State private var pages: [Page] = []
    @FocusState private var isEditing: Bool
    /// Choose Other Screenshots…: the picker, over the sheet.
    @State private var isPickingScreenshots = false
    /// Screenshots that came while the review was up: read once the pages have gone back to the start.
    @State private var screenshotsAfterReset: [Data]?

    enum Page: Hashable {
        case review
        /// Search for another song for the line with this reference ID.
        case search(String)
        case summary
    }

    // MARK: - Body

    var body: some View {
        Group {
            #if os(iOS)
            phone
            #else
            mac
            #endif
        }
        .background(Color.nightNavy)
        #if DEBUG
        .takeDirector(.paste, ready: !library.songs.isEmpty && Self.takeLines.count == 5) { action, _ in
            guard case .pasteLine(let count) = action else { return }
            model.text = Self.takeLines.prefix(count).joined(separator: "\n")
            if pages.isEmpty {
                readNotes()
            } else {
                model.read(music: music, library: library)
            }
        }
        // For the store screenshots: `-StarhopPasteNotesText "line|line|..."` fills the notes (`|` is a new
        // line) and `-StarhopPasteNotesRead YES` then taps Read Notes.
        .task {
            guard let text = DebugFlags.string("StarhopPasteNotesText") else { return }
            model.text = text.replacingOccurrences(of: "|", with: "\n")
            guard TakeDirector.selected?.name != .paste, DebugFlags.bool("StarhopPasteNotesRead") else { return }
            try? await Task.sleep(for: .milliseconds(600))
            if model.read(music: music, library: library) { pages = [.review] }
        }
        #endif
        // Delete and the arrow keys are for the text while the sheet is up.
        .onAppear { app.isEditingText = true }
        .onDisappear {
            app.isEditingText = false
            // The sheet closing, from any page (Cancel on the review, a swipe, Done): the matching goes with
            // it. It had stopped only when the pages emptied, so a review closed mid-match went on asking
            // Apple Music for lines nobody would see.
            model.stop()
        }
        .onChange(of: model.result) { _, result in
            guard result != nil else { return }
            #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
            withAnimation(Motion.standard.current) { pages.append(.summary) }
        }
        // Back to the text: matching stops and the review goes.
        .onChange(of: pages) { _, pages in
            guard pages.isEmpty else { return }
            model.reset()
            if let images = screenshotsAfterReset {
                screenshotsAfterReset = nil
                model.readScreenshots(images, music: music, library: library)
            }
        }
        // Screenshots picked from Add Songs or a menu, or dropped on the window, wait in the app model.
        .onChange(of: app.pendingScreenshots?.id, initial: true) { takeScreenshots() }
        // Screenshots read, with songs: on to the review, as Read Notes goes.
        .onChange(of: screenshotsReadWithSongs) { _, ready in
            guard ready, pages.isEmpty else { return }
            #if DEBUG
            // `-StarhopLinkInOrder YES` (the art director's shots): the review opens with Link Them in Order on.
            if DebugFlags.bool("StarhopLinkInOrder"), (model.parsed?.refs.count ?? 0) > 1 { model.linkInOrder = true }
            #endif
            withAnimation(Motion.standard.current) { pages = [.review] }
        }
        .screenshotPicker(isPresented: $isPickingScreenshots) { images in
            readScreenshots(images)
        }
    }

    // MARK: - iPhone and iPad

    #if os(iOS)
    private var phone: some View {
        NavigationStack(path: $pages) {
            rootPage
                .navigationTitle(rootTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .cancel) { onDone() }
                    }
                    if model.screenshots == nil {
                        ToolbarItem(placement: .primaryAction) { readButton }
                    }
                }
                .navigationDestination(for: Page.self) { page in
                    switch page {
                    case .review:
                        reviewPage
                            .navigationTitle(reviewTitle)
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(placement: .primaryAction) { importButton }
                            }
                            .safeAreaInset(edge: .bottom, spacing: 0) {
                                if model.importFailed {
                                    NotesBottomBar { importFailedNote }
                                }
                            }
                    case let .search(referenceID):
                        NoteSearchPage(reference: model.parsed?.ref(referenceID)) { choice in
                            model.choose(choice, for: referenceID)
                            pages.removeAll { $0 == .search(referenceID) }
                        }
                    case .summary:
                        summaryPage
                            .navigationBarBackButtonHidden(true)
                            .safeAreaInset(edge: .bottom, spacing: 0) {
                                NotesBottomBar { summaryButtons }
                            }
                    }
                }
        }
    }
    #endif

    // MARK: - Mac

    #if os(macOS)
    private var mac: some View {
        VStack(spacing: 0) {
            macHeader
            Divider()
            Group {
                switch pages.last {
                case nil: rootPage
                case .review?: reviewPage
                case let .search(referenceID)?:
                    NoteSearchPage(reference: model.parsed?.ref(referenceID)) { choice in
                        model.choose(choice, for: referenceID)
                        pop()
                    }
                case .summary?: summaryPage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            macFooter
        }
        .frame(width: 520, height: 640)
        .onAppear { isEditing = true }
    }

    private var macHeader: some View {
        Group {
            switch pages.last {
            case nil: rootTitle
            case .review?: reviewTitle
            case .search?: Text(.pasteNotesSearchTitle)
            case .summary?: Text(.pasteNotesTitle)
            }
        }
        .font(.headline)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 10)
        .accessibilityAddTraits(.isHeader)
    }

    private var macFooter: some View {
        HStack(spacing: 8) {
            switch pages.last {
            case nil:
                Spacer(minLength: 0)
                // The system's glass buttons, as the review page's Back and Import: Cancel the plain glass,
                // Read Notes the sheet's one gold (`NotesGoldButton`). Bare words until 2026-11-29; glass
                // buttons are the native macOS 26 control, not the template capsules art-bar.md 16 means.
                Button { onDone() } label: {
                    Text(.actionCancel)
                        .foregroundStyle(Color.ink1)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("pasteNotes.cancel")
                if model.screenshots == nil {
                    NotesGoldButton(title: .pasteNotesRead) { readNotes() }
                        .disabled(!hasText)
                        .keyboardShortcut(.return, modifiers: .command)
                        .accessibilityIdentifier("pasteNotes.read")
                }
            case .review?:
                Button { pop() } label: { Text(.commandBack) }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.glass)
                if model.importFailed { importFailedNote }
                Spacer(minLength: 0)
                NotesGoldButton(title: .pasteNotesImport) { importNotes() }
                    .disabled(!canImport)
                    .keyboardShortcut(.return, modifiers: .command)
                    .accessibilityIdentifier("pasteNotes.import")
            case .search?:
                Button { pop() } label: { Text(.commandBack) }
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.glass)
                Spacer(minLength: 0)
            case .summary?:
                Spacer(minLength: 0)
                summaryButtons
            }
        }
        .controlSize(.large)
        .padding(12)
    }

    private func pop() {
        withAnimation(Motion.standard.current) {
            if !pages.isEmpty { pages.removeLast() }
        }
    }
    #endif

    // MARK: - 1. The notes, or the screenshots

    private var rootTitle: Text {
        model.screenshots == nil ? Text(.pasteNotesTitle) : Text(.screenshotsTitle)
    }

    /// The notes' text, or, while screenshots are read (and when they had no songs), their page.
    @ViewBuilder
    private var rootPage: some View {
        if let reading = model.screenshots {
            screenshotsPage(reading)
        } else {
            notesPage
        }
    }

    /// The thumbnails with "Reading 2 of 3" under them; then, when no screenshot had songs, the empty state:
    /// what happened in 22 pt bold, what to try in 15 pt `ink2`, and Choose Other Screenshots…, the page's gold
    /// action. Screenshots with songs go straight on to the review.
    private func screenshotsPage(_ reading: ScreenshotReading) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenshotStrip(
                shots: reading.shots,
                count: reading.readingNumber.map { Text(.screenshotsReading($0, reading.shots.count)) }
            )
            if reading.foundNothing {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(.screenshotsEmptyTitle)
                            .font(.title2.bold())
                            .foregroundStyle(.primary)
                            .accessibilityAddTraits(.isHeader)
                        Text(.screenshotsEmptyLine)
                            .font(.subheadline)
                            .foregroundStyle(.ink2)
                    }
                    ScreenshotsChooseOther {
                        isPickingScreenshots = true
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .transition(.opacity)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.nightNavy)
        .animation(Motion.standard, value: reading.foundNothing)
    }

    private var screenshotsReadWithSongs: Bool {
        model.screenshots?.songs?.songs.isEmpty == false && model.parsed != nil
    }

    /// Screenshots waiting in the app model: taken, and read here.
    private func takeScreenshots() {
        guard let batch = app.pendingScreenshots else { return }
        app.pendingScreenshots = nil
        readScreenshots(batch.images)
    }

    /// Reads screenshots, from the start: over the review, the pages go back first and the reading follows.
    private func readScreenshots(_ images: [Data]) {
        isEditing = false
        if pages.isEmpty {
            model.readScreenshots(images, music: music, library: library)
        } else {
            screenshotsAfterReset = images
            pages = []
        }
    }

    private var notesPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                TextEditor(text: $model.text)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .focused($isEditing)
                    .accessibilityLabel(Text(.pasteNotesField))
                    .accessibilityIdentifier("pasteNotes.text")
                    .padding(8)
                if model.text.isEmpty {
                    // Centred, so it needs no alignment with the text box's own insets.
                    Text(.pasteNotesExample)
                        .font(.body)
                        // An example, not words to read: at accessibility sizes it stays the largest standard
                        // size, so all three lines fit the box rather than ending in "…" after the first.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.ink2)
                        .padding(24)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.surface1, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.hairline))
            pasteButton
            VStack(alignment: .leading, spacing: 4) {
                Text(.pasteNotesHintLink)
                Text(.pasteNotesHintMashup)
                if model.foundNoSongs {
                    Text(.pasteNotesEmpty)
                        .foregroundStyle(.goldText)
                        .padding(.top, 4)
                        .transition(.opacity)
                }
            }
            .font(.footnote)
            .foregroundStyle(.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Whole, however large the text: the text box gives way, not the hints (they were cut with "…").
            .fixedSize(horizontal: false, vertical: true)
            .animation(Motion.standard, value: model.foundNoSongs)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .onChange(of: model.text) { model.clearEmptyNote() }
    }

    /// The system's paste button (no permission banner), borderless: its glyph and the word, under the text box
    /// at the leading edge. Not a pill. On iOS the system's control always draws its own fill, in the tint, and
    /// pastes only while it's legible; tinted the night it sits on, the fill can't be seen, and the words keep
    /// the system's contrast. On the Mac it's tinted `ink1`, so it reads as it does on iPad: `ink1` while there's
    /// something to paste, dimmed by the system to the night's grey while there isn't. Read Notes is the sheet's
    /// one gold (the group C gate, path-and-add.md).
    ///
    /// It takes an image too (a screenshot just taken): that's read as Read Screenshots reads one. Text on the
    /// clipboard wins, as before.
    private var pasteButton: some View {
        PasteButton(supportedContentTypes: PastedItems.types) { providers in
            PastedItems.load(providers) { pasted in
                model.text = model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? pasted : model.text + "\n\n" + pasted
            } images: { images in
                readScreenshots(images)
            }
        }
        .labelStyle(.titleAndIcon)
        .buttonStyle(.borderless)
        #if os(iOS)
        .tint(Color.nightNavy)
        // The unseen fill's inset, given back, so the glyph lines up with the text box and the hints.
        .padding(.leading, -12)
        #else
        .tint(Color.ink1)
        #endif
        .accessibilityIdentifier("pasteNotes.paste")
    }

    private var hasText: Bool {
        !model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    #if DEBUG
    /// Each cue reads the paste up through the next line, retaining the previous line's context (video.md).
    private static let takeLines = DebugFlags.string("StarhopPasteNotesText")?.split(separator: "|") ?? []
    #endif

    /// Read Notes, the confirm word: `goldText` semibold, as Jot's Save. In the bar on iPhone and iPad (the
    /// sheet's gold tint), and beside Cancel at the Mac's foot, as a word with no capsule. Waits dimmed until
    /// there's text.
    /// Reads the pasted notes and, if there were any, shows the review.
    private func readNotes() {
        if model.read(music: music, library: library) {
            isEditing = false
            withAnimation(Motion.standard.current) { pages = [.review] }
        }
    }

    /// Read Notes in the iPhone and iPad toolbar (the Mac's is a `NotesGoldButton` in its footer).
    private var readButton: some View {
        Button {
            readNotes()
        } label: {
            Text(.pasteNotesRead)
                .fontWeight(.semibold)
        }
        .disabled(!hasText)
        .keyboardShortcut(.return, modifiers: .command)
        .accessibilityIdentifier("pasteNotes.read")
    }

    // MARK: - 2. The review

    /// "Matching 3 of 12" while lines are matched; from screenshots the count is under the thumbnails instead.
    private var reviewTitle: Text {
        model.isMatching && model.screenshots == nil
            ? Text(.pasteNotesMatching(model.matchedCount, model.total))
            : Text(.pasteNotesReviewTitle)
    }

    @ViewBuilder
    private var reviewPage: some View {
        if let parsed = model.parsed {
            NotesReview(
                parsed: parsed,
                rows: model.rows,
                linkInOrder: model.screenshots != nil && parsed.refs.count > 1 ? $model.linkInOrder : nil,
                makesSet: makesSetBinding,
                onChoose: { model.choose($0, for: $1) },
                onSearch: { pages.append(.search($0)) }
            )
            .safeAreaInset(edge: .top, spacing: 0) {
                if let reading = model.screenshots {
                    ScreenshotStrip(
                        shots: reading.shots,
                        count: model.isMatching ? Text(.pasteNotesMatching(model.matchedCount, model.total)) : nil
                    )
                    .background(Color.nightNavy)
                }
            }
        }
    }

    /// Something to write: new songs, transitions or ideas, or, with Make a set on, a set of songs the library
    /// already has (a list of them is nothing new on its own, but its set is).
    private var canImport: Bool {
        guard !model.isMatching, model.result == nil, let plan = model.plan() else { return false }
        return !plan.isEmpty || (model.makesSet && !plan.songOrder.isEmpty)
    }

    /// "Make a set from these songs", asked of the free plan as New Set asks it: turned on with the free plan's one
    /// set taken, the plans sheet comes up (`PlanUse.newSet`, the set limit's own headline) and the switch stays off.
    private var makesSetBinding: Binding<Bool> {
        Binding {
            model.makesSet
        } set: { isOn in
            if isOn, !proGate(.newSet) { return }
            model.makesSet = isOn
        }
    }

    /// Import, as the free plan has it (`PlanUse.pastedNotes`): under the limit the whole paste comes in, as
    /// a file's import does, and if that takes the library over, the plans sheet offers to keep them all.
    /// At the limit, a paste that adds transitions is stopped with the plans sheet. A set made with it asks for
    /// the free plan's one set first, as New Set does (1.1.1).
    private func importNotes() {
        let plan = model.plan()
        let planned = plan?.transitions ?? []
        let new = planned.count { library.transition(TransitionID.make(from: $0.from, to: $0.to, kind: $0.kind)) == nil }
        guard proGate(.pastedNotes(newTransitions: new)) else { return }
        let makesSet = model.makesSet && plan?.songOrder.isEmpty == false
        if makesSet { guard proGate(.newSet) else { return } }
        let before = library.transitions.count
        let setName = makesSet
            ? PasteNotesModel.setName(from: model.screenshots == nil ? .notes : .screenshots, among: library.setlists.map(\.name))
            : nil
        model.performImport(actions: actions, setName: setName)
        guard model.result != nil,
              let reason = PlanAllowance.afterImport(isPro: proGate.isPro, transitionsBefore: before, transitionsAfter: before + new)
        else { return }
        proGate.present(reason)
    }

    private var importButton: some View {
        Button {
            importNotes()
        } label: {
            Text(.pasteNotesImport)
                .fontWeight(.semibold)
        }
        .disabled(!canImport)
        .keyboardShortcut(.return, modifiers: .command)
        .accessibilityIdentifier("pasteNotes.import")
    }

    private var importFailedNote: some View {
        Text(.pasteNotesFailed)
            .font(.footnote)
            .foregroundStyle(.ink2)
    }

    // MARK: - 3. The summary

    /// What came in, one line each: the first is the headline.
    private var summaryLines: [LocalizedStringResource] {
        guard let result = model.result else { return [] }
        var lines: [LocalizedStringResource] = []
        if result.transitions > 0 { lines.append(.pasteNotesDoneTransitions(result.transitions)) }
        if result.newSongs > 0 { lines.append(.pasteNotesDoneSongs(result.newSongs)) }
        if let name = result.setName { lines.append(.appleMusicImportDoneSet(name)) }
        if result.ideas > 0 { lines.append(.pasteNotesDoneIdeas(result.ideas)) }
        return lines
    }

    private var summaryPage: some View {
        let lines = summaryLines
        return ContentUnavailableView {
            Label {
                Text(lines.first ?? .pasteNotesDoneNothing)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            } icon: {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(.goldText)
            }
        } description: {
            VStack(spacing: 4) {
                ForEach(Array(lines.dropFirst().enumerated()), id: \.offset) { _, line in
                    Text(line)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // A pushed page draws the system grey unless told; the bar under it is the night.
        .background(Color.nightNavy)
    }

    /// Done, and the gold way on: Open Set when the import made a set (1.1.1), else Show in Star Map. Beside the gold
    /// one Done is the plain glass in `ink1`, so only the gold one reads as the way on, and at accessibility sizes the
    /// gold one goes over it (`DoneAndGoldLayout`); alone, Done keeps the sheet's gold words, full width.
    @ViewBuilder
    private var summaryButtons: some View {
        let setID = model.result?.setID
        let songID = model.result?.showSongID
        if setID != nil || songID != nil {
            DoneAndGoldLayout(stacks: dynamicTypeSize.isAccessibilitySize) {
                summaryDone(beside: true)
                if let setID {
                    // The set is the payoff: its page, not the Star Map.
                    NotesGoldButton(title: .importOpenSet) {
                        app.openMadeSets([setID])
                        onDone()
                    }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("pasteNotes.openSet")
                } else if let songID {
                    NotesGoldButton(title: .commandShowOnMap) {
                        app.showOnMap(songID)
                        onDone()
                    }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("pasteNotes.showMap")
                }
            }
        } else {
            summaryDone(beside: false)
        }
    }

    private func summaryDone(beside: Bool) -> some View {
        Button { onDone() } label: {
            Group {
                if beside {
                    Text(.actionDone).foregroundStyle(Color.ink1)
                } else {
                    Text(.actionDone)
                }
            }
                .font(.body.weight(.semibold))
                #if os(iOS)
                // Its own width beside the gold one, so that keeps to one line; the row's width alone or stacked.
                .frame(maxWidth: beside && !dynamicTypeSize.isAccessibilitySize ? nil : .infinity)
                .padding(.horizontal, beside ? 10 : 0)
                #endif
        }
        .buttonStyle(.glass)
        .keyboardShortcut(beside ? .cancelAction : .defaultAction)
        .controlSize(.large)
        .accessibilityIdentifier("pasteNotes.done")
    }
}

// MARK: - Presenting

extension View {
    /// Presents Paste Notes as a sheet: a form sheet on iPhone and iPad, a 520×640 sheet on the Mac.
    /// `PasteNotesSheet.onDone` closes it.
    /// `onDismiss` runs once the sheet has gone, as an import's Open Set needs (`AppModel.importSheetDidDismiss`).
    func pasteNotesSheet(isPresented: Binding<Bool>, onDismiss: (() -> Void)? = nil) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            PasteNotesSheet { isPresented.wrappedValue = false }
                .preferredColorScheme(.dark)
                .presentsPlans()
                #if os(iOS)
                // Outside RootView's tint: the ✕ and Import go gold like Jot's (desk 2026-11-17-imports, 1).
                .tint(.goldText)
                .presentationDetents([.large])
                .presentationSizing(.form)
                #endif
        }
    }
}

// MARK: - Parts

/// A gold button (goldInk on starGold, never white on gold): full width on touch, its own width on the Mac.
/// Disabled, it waits quietly as the system's plain glass with an `ink3` label, so it reads as waiting, not
/// broken (desk 2026-11-17-whole-app, item 12; a hand-filled `surface2` capsule until 2026-11-29).
struct NotesGoldButton: View {
    let title: LocalizedStringResource
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        if isEnabled {
            Button(action: action) {
                label.foregroundStyle(.goldInk)
            }
            .buttonStyle(.glassProminent)
            .tint(.starGold)
            .controlSize(.large)
        } else {
            Button(action: action) {
                label.foregroundStyle(Color.ink3)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
        }
    }

    private var label: some View {
        Text(title)
            .font(.body.weight(.semibold))
            #if os(iOS)
            .frame(maxWidth: .infinity)
            #endif
            .padding(.horizontal, 6)
    }
}

/// Choose Other Screenshots… under "Starhop couldn't find songs in that": the empty page's in-page action, set as
/// Add Next… and Add Songs… are, its glyph and words in `goldText` at the body size (17pt), 24pt under the line and
/// leading-aligned with it, on a 44pt target (docs/design/screenshot-import.md, When nothing is found).
private struct ScreenshotsChooseOther: View {
    let action: () -> Void

    /// The words' line at the body size: the 44pt target's room above them counts toward the 24pt.
    @ScaledMetric(relativeTo: .body) private var line: CGFloat = 22

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.body.weight(.semibold))
                    .accessibilityHidden(true)
                Text(.screenshotsChooseOther)
                    .font(.body)
            }
            .foregroundStyle(Color.goldText)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 24 - max(0, (44 - line) / 2))
        .accessibilityIdentifier("pasteNotes.chooseScreenshots")
    }
}

#if os(iOS)
/// What sits under the page on iPhone and iPad: a hairline, then the controls, 20pt from the sides.
struct NotesBottomBar<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        content
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(Color.nightNavy)
            .overlay(alignment: .top) {
                Rectangle().fill(Color.hairline).frame(height: 1 / displayScale)
            }
    }
}
#endif

#if DEBUG
#Preview("Dark") {
    let library = LibraryModel()
    PasteNotesSheet(onDone: {})
        .environment(AppleMusic())
        .environment(library)
        .environment(LibraryActions(library: library))
        .environment(AppModel())
        .environment(PreviewPlayer())
        .preferredColorScheme(.dark)
}
#endif
