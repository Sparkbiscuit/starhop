import StarhopCore
import SwiftUI

/// The transition editor (docs/design/m1-screens.md, Transition): a `Form` for one saved transition. Every
/// control writes through at once, as one undo step (`LibraryActions`); there's no Save button.
///
/// - `.sheet`: iPhone, from wherever it's opened (`AppModel.presentedTransition`). The `.large` detent, an
///   inline title ("Transition", or "Mashup"), and Done.
/// - `.inspector`: iPad and the Mac, in the inspector column. 64pt art, no title bar.
/// - `.pushed`: iPhone, pushed in place inside the Song Picker's sheet after a pick. The picker hides the
///   back button and brings its own Done.
///
/// Top to bottom: the two songs and the hop between them with the star, the facts strip (as the Song page's),
/// How It Went (rating, status, technique), Keys, Cue Points, Notes, and Delete Transition, a red word at the
/// foot that asks once with a confirmation dialog. On iPhone and iPad all of it is on the night, with no boxes;
/// the Mac's rows under the strip are the system's grouped rows. A deleted transition closes its sheet or
/// inspector (`AppModel.closeTransition`).
///
/// Share (docs/design/pair-card.md, 2) sends the pair card, free: Proven once the transition's been tried, else
/// its band. In the sheet's leading toolbar group; on iPad and the Mac in the inspector's top row, with the way
/// back to the song it was opened from. As the menus' Share as Image does, it opens the share sheet at once with
/// the question for its preview, and the card renders only when a destination asks for the file: the inspector
/// opens often, and drawing a whole-library sky on each open cost the main actor. Not in the sample sky, which
/// nothing shares from (docs/design/sample-sky.md).
struct TransitionEditor: View {
    enum Layout: Sendable {
        case sheet
        case inspector
        case pushed
    }

    let id: String
    var layout: Layout

    @Environment(LibraryModel.self) private var library
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.isSampleSky) private var isSampleSky
    /// The transition has been on screen, so its going missing (an undo of its save, a delete elsewhere)
    /// means close the editor. Until then it's only the library not having caught up with the write that
    /// made it, a moment behind.
    @State private var hasSeenTransition = false

    private var transition: StarhopCore.Transition? {
        // The library's lookups by ID aren't tracked, so this is what makes the editor follow the library:
        // `revision` moves with every change to a song or a transition.
        _ = library.revision
        return library.transition(id)
    }

    var body: some View {
        let share = pairCardFile
        switch layout {
        case .sheet:
            NavigationStack {
                content
                    .toolbar {
                        // Leading, where the sheet has room, as Find a Path's Share is in its own group.
                        if !isSampleSky {
                            ToolbarItem(placement: Self.leadingPlacement) {
                                shareButton(share)
                            }
                        }
                        // Not `.confirmationAction`: its prominent fill in the app's gold would carry white.
                        ToolbarItem(placement: .primaryAction) {
                            Button {
                                dismiss()
                            } label: {
                                Text(.actionDone)
                            }
                        }
                    }
            }
            #if os(iOS)
            .presentationDetents([.large])
            #endif
        case .inspector:
            content
                .safeAreaInset(edge: .top, spacing: 0) { inspectorHeader(share) }
        case .pushed:
            content
        }
    }

    private static var leadingPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }

    // MARK: - Share

    /// The pair card for the transition: Proven once it's been tested, played or rated, else the mix check's
    /// band for the pair. Nothing renders until the share sheet asks for the file (`PairCardFile`). Not over the
    /// Song Picker, whose sheet has its own bar, nor in the sample sky.
    private var pairCardFile: PairCardFile? {
        guard layout != .pushed, !isSampleSky, let transition, let card = PairCard.make(transition, in: library) else {
            return nil
        }
        return PairCardFile(card: card, library: library, locale: locale)
    }

    /// On whenever the transition has a pair card.
    private func shareButton(_ file: PairCardFile?) -> some View {
        CardShareButton(file: file, identifier: "transition.share")
    }

    /// The inspector's top row: the way back to the song it was opened from, when there is one, and Share at the
    /// trailing end in its glass, as Find a Path's header row has it on the Mac (not in the sample sky). With
    /// neither (the sample sky, opened from the Star Map) there's no row at all, not an empty 44 pt band: what it
    /// holds follows from where the inspector is, never from a tap.
    @ViewBuilder
    private func inspectorHeader(_ share: PairCardFile?) -> some View {
        let back = backSong
        if back != nil || !isSampleSky {
            HStack(spacing: 12) {
                if let back { backToSong(back) }
                Spacer(minLength: 0)
                if !isSampleSky {
                    shareButton(share)
                        .buttonStyle(.glass)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(Color.nightNavy)
        }
    }

    /// The song the inspector was opened from, when it's one of the transition's ends; otherwise there's nothing
    /// to go back to.
    private var backSong: Song? {
        guard let transition, let songID = app.inspectorSongID, transition.from == songID || transition.to == songID else {
            return nil
        }
        return library.song(songID)
    }

    /// Over a transition opened from a song's links, the way back to that song: "‹ Language" in gold. Without it
    /// the song was gone until another row was picked (the 2026-11-24 walk).
    private func backToSong(_ song: Song) -> some View {
        Button {
            withAnimation(Motion.standard.current) { app.inspectedTransitionID = nil }
        } label: {
            Label {
                Text(verbatim: song.display.title).lineLimit(1)
            } icon: {
                Image(systemName: "chevron.left").fontWeight(.semibold)
            }
            .font(.body)
            .foregroundStyle(Color.goldText)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(.commandBackTo(song.display.title)))
        // Voice Control: the title it shows, or Back.
        .accessibilityInputLabels([Text(verbatim: song.display.title), Text(.commandBackTo(song.display.title)), Text(.commandBack)])
        .help(Text(.commandBackTo(song.display.title)))
        .accessibilityIdentifier("inspector.backToSong")
    }

    @ViewBuilder
    private var content: some View {
        Group {
            if let transition, let from = library.song(transition.from), let to = library.song(transition.to) {
                TransitionForm(transition: transition, from: from, to: to, layout: layout)
            } else {
                Color.nightNavy
            }
        }
        .modifier(EditorTitle(layout: layout, title: title))
        .onChange(of: transition != nil, initial: true) { _, exists in
            if exists {
                hasSeenTransition = true
            } else if hasSeenTransition {
                close()
            }
        }
    }

    private var title: LocalizedStringResource {
        transition?.kind == .mashup ? .mapStatusMashup : .transitionTitle
    }

    /// The transition is gone: its sheet or inspector closes, or the pushed editor steps back to the picker.
    private func close() {
        switch layout {
        case .sheet, .inspector: app.closeTransition(id)
        case .pushed: dismiss()
        }
    }
}

/// The title in the navigation bar: inline, over the sheet and the pushed page. The inspector has no title
/// bar, and a title there would rename the Mac's window.
private struct EditorTitle: ViewModifier {
    let layout: TransitionEditor.Layout
    let title: LocalizedStringResource

    func body(content: Content) -> some View {
        switch layout {
        case .sheet, .pushed:
            #if os(iOS)
            content
                .navigationTitle(Text(title))
                .navigationBarTitleDisplayMode(.inline)
            #else
            content
                .navigationTitle(Text(title))
            #endif
        case .inspector:
            content
        }
    }
}

// MARK: - The form

/// The editor's content for a transition that's there, with both its songs. The controls show what they've
/// just been set to straight away (the library's observation delivers a moment after each write) and follow
/// the library when something else changes the transition: an undo, the Transition menu's keys.
private struct TransitionForm: View {
    let transition: StarhopCore.Transition
    let from: Song
    let to: Song
    let layout: TransitionEditor.Layout

    @Environment(AppModel.self) private var app
    @Environment(LibraryActions.self) private var actions
    @Environment(PreviewPlayer.self) private var player
    @FocusState private var focus: TransitionField?
    @State private var rating: Int
    @State private var status: TransitionStatus
    @State private var technique: Technique?
    @State private var starred: Bool
    @State private var isConfirmingDelete = false
    /// This editor has set `AppModel.isEditingText`, and so owes the window its putting back.
    @State private var isHoldingEditingText = false

    init(transition: StarhopCore.Transition, from: Song, to: Song, layout: TransitionEditor.Layout) {
        self.transition = transition
        self.from = from
        self.to = to
        self.layout = layout
        _rating = State(initialValue: transition.rating.value)
        _status = State(initialValue: transition.status)
        _technique = State(initialValue: transition.technique)
        _starred = State(initialValue: transition.starred)
    }

    private var id: String { transition.id }

    /// Rated, tested or played, as the chips go neutral.
    private var isProven: Bool {
        rating > 0 || status >= .tested
    }

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                #if os(macOS)
                // The Mac's grouped Form boxes a section's rows whatever their background, so the songs and the strip
                // are a section's header, which sits on the night (desk/2026-11-28-app-audit.md, the gate on G).
                Section {
                } header: {
                    VStack(spacing: 12) {
                        songs
                        facts
                    }
                }
                #else
                Section {
                    songs
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                Section {
                    facts
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                #endif

                // On the night, no box (desk/2026-11-28-app-audit.md, G): the rating, the status and the technique
                // grouped by space under their header, with no lines between them.
                Section {
                    RatingStar(rating: rating, onChange: setRating)
                    StatusPicker(status: status, onChange: setStatus)
                    TechniquePicker(technique: technique, onChange: setTechnique)
                } header: {
                    Text(.transitionSectionHowItWent)
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)

                // Playing a song in another key for this hop (Nick, 2026-11-17: "Wasted in G flat rather than D").
                // The songs keep their own keys everywhere else.
                Section {
                    PlayedKeyRow(song: from, key: transition.fromKey) { actions.setPlayedKey($0, into: false, for: id) }
                    PlayedKeyRow(song: to, key: transition.toKey) { actions.setPlayedKey($0, into: true, for: id) }
                } header: {
                    Text(.transitionSectionKeys)
                }
                .onTheNight()

                Section {
                    CuePointRow(transitionID: id, end: .out, song: from, seconds: transition.outAt, focus: $focus)
                    CuePointRow(transitionID: id, end: .into, song: to, seconds: transition.inAt, focus: $focus)
                    // Hear where you'd bring the second song in: whole songs only (a preview is 30 seconds from
                    // somewhere else in the song), so only for an Apple Music subscriber, and only with a cue.
                    if let cue = transition.inAt ?? to.cues.mixIn, player.playsInFull(to) {
                        CuePlayRow(song: to, seconds: cue)
                    }
                } header: {
                    Text(.transitionSectionCues)
                }
                .onTheNight()

                Section {
                    TransitionNotes(transitionID: id, stored: transition.notes, focus: $focus)
                } header: {
                    Text(.songSectionNotes)
                }
                .onTheNight()

                Section {
                    deleteRow
                        .id(Self.deleteRowID)
                }
                .onTheNight()
            }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Color.nightNavy)
            #if os(iOS)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .accessibilityIdentifier("transition.editor")
            .onChange(of: transition.rating.value) { _, new in rating = new }
            .onChange(of: transition.status) { _, new in status = new }
            .onChange(of: transition.technique) { _, new in technique = new }
            .onChange(of: transition.starred) { _, new in starred = new }
            // While a field has the keyboard the plain-key shortcuts (Space, N, 0 to 5) leave the keys to it.
            .onChange(of: focus) { _, new in
                setEditingText(new != nil)
            }
            // The editor going away (a swipe, another row chosen) can take a focused field with it without the
            // focus change being seen, so what this editor set it puts back.
            .onDisappear { setEditingText(false) }
            #if DEBUG
            // `-StarhopTransitionScroll end`: down to Delete Transition, for shots of the lower sections.
            .task {
                guard DebugLaunch.transitionScrollsToEnd else { return }
                try? await Task.sleep(for: .milliseconds(700))
                proxy.scrollTo(Self.deleteRowID, anchor: .bottom)
            }
            #endif
        }
    }

    /// Tells the window a text field here has the keyboard, and only ever takes back what this editor set:
    /// the Song Picker, under the pushed editor, has a search field of its own.
    private func setEditingText(_ isEditing: Bool) {
        if isEditing {
            app.isEditingText = true
            isHoldingEditingText = true
        } else if isHoldingEditingText {
            app.isEditingText = false
            isHoldingEditingText = false
        }
    }

    // MARK: - Delete

    /// Delete Transition's row, for `-StarhopTransitionScroll end` to scroll to.
    private static let deleteRowID = "transition.deleteRow"

    /// The two songs and the hop between them, with the star.
    private var songs: some View {
        TransitionHeader(
            from: from, to: to, kind: transition.kind, status: status, artSize: layout == .inspector ? 64 : 88,
            isStarred: starred, onToggleStar: toggleStar, onOpenSong: open
        )
        .padding(.vertical, 4)
    }

    /// The strip: key, tempo and energy, as the Song page's.
    private var facts: some View {
        TransitionFacts(from: from, to: to, isProven: isProven, fromKey: transition.fromKey, toKey: transition.toKey)
    }

    private var deleteRow: some View {
        Button(role: .destructive) {
            isConfirmingDelete = true
        } label: {
            Text(.commandDeleteTransition)
        }
        .accessibilityIdentifier("transition.delete")
        // Asks once, with the dialog's own button; the Transition menu's ⌘⌫ doesn't (call 5).
        .confirmationDialog(
            Text(.commandDeleteTransition), isPresented: $isConfirmingDelete, titleVisibility: .hidden
        ) {
            Button(role: .destructive) {
                delete()
            } label: {
                Text(.commandDeleteTransition)
            }
        }
    }

    private func delete() {
        actions.deleteTransition(id)
        switch layout {
        case .sheet, .inspector:
            app.closeTransition(id)
        case .pushed:
            // Over the picker's sheet: close it too.
            app.closeTransition(id)
            app.dismissPicker()
        }
    }

    // MARK: - Changes

    private func setRating(_ value: Int) {
        rating = value
        // Rating an idea makes it Tested, in the same undo step (call 6).
        if value > 0, status == .idea { status = .tested }
        actions.setRating(value, for: id)
    }

    private func setStatus(_ value: TransitionStatus) {
        status = value
        actions.setStatus(value, for: id)
    }

    private func setTechnique(_ value: Technique?) {
        technique = value
        actions.setTechnique(value, for: id)
    }

    private func toggleStar() {
        starred.toggle()
        actions.setStarred(starred, for: id)
    }

    /// Tapping one of the two songs opens it: the sheet closes and the song is pushed on iPhone, and the
    /// inspector shows it on iPad and the Mac.
    private func open(_ song: Song) {
        app.closeTransition(id)
        if layout == .pushed { app.dismissPicker() }
        app.showSong(song.id)
    }
}

private extension View {
    /// Keys, Cue Points, Notes and Delete on iPhone and iPad: rows on the night with no box, as the Song page's
    /// Notes are (rows.md 4), keeping the hairline between two rows (desk/2026-11-28-app-audit.md, G). The
    /// Mac's grouped rows are the system's, like System Settings.
    func onTheNight() -> some View {
        #if os(iOS)
        listRowBackground(Color.clear)
        #else
        self
        #endif
    }
}

/// One song's key for this transition: its own, or another it's played in (pitched or shifted on the
/// decks), with the shift in semitones. A menu of the 24 keys in wheel order.
struct PlayedKeyRow: View {
    let song: Song
    let key: MusicalKey?
    let onChange: (MusicalKey?) -> Void

    private var played: MusicalKey? { key ?? song.effectiveKey }

    var body: some View {
        Menu {
            Button {
                onChange(nil)
            } label: {
                Text(.transitionKeyOwn(song.effectiveKey.map(KeyName.code) ?? String(localized: .transitionFactUnknown)))
            }
            Divider()
            ForEach(CamelotKey.all, id: \.self) { camelot in
                let musical = Camelot.fromCamelot(camelot)
                Button {
                    onChange(musical == song.effectiveKey ? nil : musical)
                } label: {
                    if musical == played {
                        Label { Text(verbatim: camelot.code + "  " + KeyName.long(musical)) } icon: { Image(systemName: "checkmark") }
                    } else {
                        Text(verbatim: camelot.code + "  " + KeyName.long(musical))
                    }
                }
                // "2B, F sharp major", sharps and flats as words.
                .accessibilityLabel(Text(verbatim: KeyName.accessibilityLabel(musical)))
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                // Wraps to two lines rather than cutting the song's name, with the badge on the first
                // (desk 2026-11-17-full-songs).
                Text(.transitionKeyPlays(song.display.title))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let shift = Self.semitones(from: song.effectiveKey, to: key), let own = song.effectiveKey {
                    // "10B +4": where it's moved from, and how far (desk 2026-11-17-keys).
                    Text(verbatim: KeyName.code(own) + " " + shift)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.ink2)
                        .accessibilityLabel(Text(.transitionKeyShiftSpoken(shift, KeyName.accessibilityLabel(own))))
                }
                KeyBadge(played, songID: song.id)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.ink3)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("transition.playedKey.\(song.id)")
    }

    /// "+4 st" or "−3 st": the shortest move from the song's own key to the one it's played in (same mode
    /// moves by the tonic; a change of mode counts from the relative). Nil when it's played as it is.
    static func semitones(from own: MusicalKey?, to played: MusicalKey?) -> String? {
        guard let own, let played, own != played else { return nil }
        var target = played
        if own.mode != played.mode {
            // Compare like with like: a minor key against its relative major.
            target = played.mode == .minor ? MusicalKey(tonic: played.tonic + 3, mode: .major) : MusicalKey(tonic: played.tonic - 3, mode: .minor)
        }
        var shift = ((target.tonic - own.tonic) % 12 + 12) % 12
        if shift > 6 { shift -= 12 }
        guard shift != 0 else { return nil }
        return (shift > 0 ? "+" : RelationWords.minus) + String(abs(shift))
    }
}
