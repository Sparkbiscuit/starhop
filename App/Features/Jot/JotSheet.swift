import StarhopCore
import StarhopSources
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Jot a Transition (docs/plans/sprint-2026-11-17.md, point 1; docs/design/navigation.md, Add): the
/// frictionless capture Starhop exists for. Nick hears Ritual, thinks it'd go into Saving Up, opens the app
/// and saves the pair, the way he'd have typed it into Notes.
///
/// Two fields, From and Into. Each searches the library as you type; a song that isn't there yet can go in
/// as typed ("Add “Ritual - Tiësto”"), and Apple Music's results join below the library's (in Into, the From
/// song's kind of music first: `IntoContext`).
/// Typing the way his notes are written fills both: "Ritual > Saving Up" moves "Saving Up" to Into the
/// moment the `>` is followed by anything (the web's notes grammar, `NotesParser`, so `→`, `->` and `x`
/// for a mashup work too). With From picked and Into empty, Into opens on the library's best matches for
/// From, with the words that say why.
///
/// Once both are picked, a rating and a note are optional; Save (⌘Return, or Return in the note) saves it
/// and closes, and the window says "Saved" with a way to see it on the Star Map. Text in From with nothing
/// picked can be kept as an idea instead. One undo takes the whole jot back, songs it added included.
///
/// Listen (docs/design/listen.md): each empty field has Shazam's button. A song it names fills the field
/// with "Matched by Shazam" and its Apple Music link under it; a pair both heard saves as Heard, dated, and
/// the sheet stays open with Into moved up into From, listening for the next song.
struct JotSheet: View {
    let request: AppModel.JotRequest

    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(AppleMusic.self) private var appleMusic
    @Environment(AppModel.self) private var app
    @Environment(\.proGate) private var proGate
    @Environment(\.dismiss) private var dismiss

    @State private var fromQuery = ""
    @State private var intoQuery = ""
    @State private var from: JotPick?
    @State private var into: JotPick?
    @State private var rating = 0
    @State private var notes = ""
    @State private var isMashup = false
    /// The key Into is played in for this hop, when not its own ("Wasted in Gflat").
    @State private var toKey: MusicalKey?
    @State private var highlight = 0
    @State private var didStart = false
    /// Apple Music's songs for the active field's text, and the text they're for.
    @State private var catalog: (query: String, results: [CatalogCandidate]) = ("", [])
    /// What Apple Music is playing as the sheet opens, offered first in From (iPhone and iPad).
    @State private var playing: JotPick?
    /// Saved: Save shows a checkmark and the sheet leaves half a second later (no toast; art-bar rule 13).
    @State private var isSaved = false
    /// The ">" hint shows until the first jot is saved.
    @AppStorage("jotHintRetired") private var hintRetired = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @FocusState private var focus: Field?

    /// The field listening now (the other dims and waits), and its listen, cancelled by Stop or the sheet
    /// closing.
    @State private var listeningSlot: Field?
    @State private var listenTask: Task<Void, Never>?
    /// What the last Listen said under a field it didn't fill.
    @State private var listenNotes: [Field: ListenNote] = [:]
    /// True while a heard pair's Into moves up into From, so the song slides rather than fades.
    @State private var isAdvancing = false
    /// VoiceOver's place: Into's Listen once From is heard.
    @AccessibilityFocusState private var listenFocus: Field?

    enum ListenNote: Hashable {
        case noMatch
        case offline
        case denied
        /// Into heard the song From holds: the DJ hasn't mixed yet. The argument is its title.
        case same(String)
    }

    enum Field: Hashable {
        case from
        case into
        case notes
    }

    /// The field whose results show: the focused one, or the first one still empty.
    private var activeSlot: Field? {
        switch focus {
        case .from? where from == nil: .from
        case .into? where into == nil: .into
        case .notes?: nil
        default: from == nil ? .from : (into == nil ? .into : nil)
        }
    }

    private var canSave: Bool {
        guard let from, let into else { return false }
        return !from.isSame(as: into)
    }

    var body: some View {
        let rows = rows(for: activeSlot)
        Group {
            #if os(iOS)
            phone(rows)
            #else
            mac(rows)
            #endif
        }
        .onAppear(perform: start)
        #if os(iOS)
        .task { await findNowPlaying() }
        #endif
        .onAppear { app.isEditingText = true }
        .onDisappear { app.isEditingText = false }
        .onDisappear { listenTask?.cancel() }
        .onChange(of: app.jotListenNudge) {
            if from == nil { listen(in: .from) } else if into == nil { listen(in: .into) }
        }
        // The split waits for a pause in typing, so letters typed while focus moves to Into aren't lost.
        .task(id: fromQuery) {
            guard JotText.split(fromQuery) != nil else { return }
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            split(fromQuery)
        }
        // Apple Music, a beat after typing stops, under the library's matches.
        .task(id: catalogKey) { await searchCatalog() }
        .onChange(of: activeSlot) { highlight = 0 }
        .onChange(of: fromQuery) {
            highlight = 0
            if !fromQuery.isEmpty { listenNotes[.from] = nil }
        }
        .onChange(of: intoQuery) {
            highlight = 0
            if !intoQuery.isEmpty { listenNotes[.into] = nil }
        }
        #if DEBUG
        .takeDirector(.jot, ready: didStart && (TakeDirector.selected?.name == .jotType || (from != nil && into != nil))) { action, _ in
            switch action {
            case .type(let count):
                fromQuery = String(TakeDirector.Name.jotLine.prefix(count))
            case .rating(let value):
                rating = value
            case .command(.save):
                save()
            default:
                break
            }
        }
        #endif
    }

    // MARK: - iPhone and iPad

    #if os(iOS)
    private func phone(_ rows: [JotRow]) -> some View {
        NavigationStack {
            FieldsOverResults(scrolls: dynamicTypeSize.isAccessibilitySize, floor: resultsFloor(rows)) {
                fieldsArea
                Divider().overlay(Color.hairline)
                results(rows)
                keptFieldProbe
            }
            .background(Color.nightNavy)
            .navigationTitle(Text(.jotTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(action: save) { saveLabel }
                        .disabled(!canSave || isSaved)
                        .keyboardShortcut(.return, modifiers: .command)
                        .accessibilityIdentifier("jot.save")
                }
            }
        }
    }

    /// The fields, in the room `FieldsOverResults` gives them over the results (docs/design/art-gaps.md, "Jot keeps
    /// what you type and what it finds in view"). Below accessibility sizes they're as tall as they are, as they
    /// always have been. At accessibility sizes a heard pair, its footnotes and the details outgrow the room (the
    /// song lines wrap, JotChip), so they scroll. Where they can't show whole beside the results' floor, their window
    /// is the kept field's block alone (`FieldsOverResults`), and whenever the kept field changes or the room does,
    /// the block's label goes to the window's top: everything else is a scroll away, never half in view (the gate,
    /// 2026-12-03). Once both songs are in with nothing typed or heard (a heard pair, Try Next), they scroll back to
    /// From, so the pair reads from its top. The scroll ends at its own top edge (`FieldsOverResults` keeps it off
    /// the bar), so nothing of the fields draws under the title bar. The indicator flashes once as they appear, so
    /// it's clear they scroll.
    ///
    /// Still two views, not one scroll at every size: one scroll matched 1.1's frames at Large, but then the
    /// accessibility audit at Large read the rating line's key and Mashup as partial Dynamic Type (ListenTests' heard
    /// pair on the phone, 3 runs of 3, 2026-12-03). 1.1 and this pass it.
    @ViewBuilder
    private var fieldsArea: some View {
        let padded = fields
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
        if dynamicTypeSize.isAccessibilitySize {
            ScrollViewReader { proxy in
                ScrollView { padded }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicatorsFlash(onAppear: true)
                    .onChange(of: keptField, initial: true) { keepInView(proxy, fieldChanged: true) }
                    .onScrollGeometryChange(for: [CGFloat].self) { [$0.containerSize.height, $0.contentSize.height] } action: { _, _ in
                        keepInView(proxy, fieldChanged: false)
                    }
            }
        } else {
            padded
        }
    }

    /// The field the sheet keeps in view (art-gaps.md's first claim): the one listening, else the note while it's
    /// typed in, else the field whose results show.
    private var keptField: Field? {
        if let listeningSlot { return listeningSlot }
        return focus == .notes ? .notes : activeSlot
    }

    /// Scrolls the kept field's block (its label, line and footnote) to the top of the fields' window; the note, the
    /// least that shows it. Where the fields fit whole there's nothing to scroll.
    ///
    /// As the kept field changes (`fieldChanged`) the scroll moves with the sheet's motion, and no field kept means
    /// From's block; once that's had time to land it's sent again, still, because a room or a height that changed
    /// mid-move left the block 2.5pt off its place (the sideways iPad at AX3). For a room or a height that changes
    /// on its own it's sent still, and only for a kept field: while the rating and the note are being looked at the
    /// fields stay where they are. Each is sent a turn later, once the update that moved focus or the room has laid
    /// out: a scroll sent inside that update can be dropped (lessons.md, 2026-11-16).
    private func keepInView(_ proxy: ScrollViewProxy, fieldChanged: Bool) {
        Task { @MainActor in
            guard let field = keptField ?? (fieldChanged ? .from : nil) else { return }
            let anchor: UnitPoint? = field == .notes ? nil : .top
            guard fieldChanged else {
                proxy.scrollTo(field, anchor: anchor)
                return
            }
            withAnimation(Motion.standard.current) { proxy.scrollTo(field, anchor: anchor) }
            try? await Task.sleep(for: .milliseconds(350))
            guard (keptField ?? .from) == field else { return }
            proxy.scrollTo(field, anchor: anchor)
        }
    }

    /// The kept field's block (its label, line and footnote) as `block` draws it, for `FieldsOverResults` to
    /// measure. Never drawn, read or focused: a copy whose field is off, with no focus binding or identifier in it
    /// (lessons.md, 2026-12-02).
    @ViewBuilder
    private var keptFieldProbe: some View {
        if dynamicTypeSize.isAccessibilitySize, let field = keptField, field != .notes {
            block(field, measuring: true)
                .padding(.horizontal, 16)
                .hidden()
                .accessibilityHidden(true)
        } else {
            Color.clear.frame(height: 0)
        }
    }

    /// The results' floor (art-gaps.md's second claim) whenever there are results: their header when one shows, the
    /// first result whole, and the top of the next, about a line. Zero with none (both songs in), so the fields take
    /// the whole sheet.
    private func resultsFloor(_ rows: [JotRow]) -> CGFloat {
        guard !rows.isEmpty, let slot = activeSlot else { return 0 }
        var floor = Self.resultInsets + floorResult + floorPeek
        if header(for: slot) != nil { floor += Self.headerPadding + floorHeader }
        // Into's results say how each mixes after From, on a line of their own.
        if slot == .into, from != nil { floor += floorRelation }
        return floor
    }

    /// The results' floor, in pieces that grow with the text (`resultsFloor`), fitted to the rows as drawn on
    /// starhop-phone and starhop-ipad from Large to AX5 (a result whose title or artists wrap is taller). The header:
    /// its line, and fixed, its padding (`nightListHeader`, 10 over and 6 under) and the 22pt the list leaves over a
    /// section (34pt at Large, 75 at AX5, and 22 over it).
    @ScaledMetric(relativeTo: .subheadline) private var floorHeader: CGFloat = 18
    private static let headerPadding: CGFloat = 38
    /// A result: its lines (the title and the artists, and at accessibility sizes the key and BPM under them), and
    /// fixed, its row insets (4 over and 4 under). 155pt at AX3, 203 at AX5.
    @ScaledMetric(relativeTo: .body) private var floorResult: CGFloat = 62.5
    private static let resultInsets: CGFloat = 8
    /// The line Into's results add, how each mixes after From (`.footnote`).
    @ScaledMetric(relativeTo: .footnote) private var floorRelation: CGFloat = 16.5
    /// The top of the next result: about one line.
    @ScaledMetric(relativeTo: .body) private var floorPeek: CGFloat = 22
    #endif

    // MARK: - Mac

    #if os(macOS)
    private func mac(_ rows: [JotRow]) -> some View {
        VStack(spacing: 0) {
            Text(.jotTitle)
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 10)
                .accessibilityAddTraits(.isHeader)
            fields
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
                .layoutPriority(1)
            Divider()
            results(rows)
            Divider()
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(action: save) { saveLabel }
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!canSave || isSaved)
                    .accessibilityIdentifier("jot.save")
            }
            .buttonStyle(.glass)
            .padding(12)
        }
        .frame(width: 520, height: 600)
        .background(Color.nightNavy)
    }
    #endif

    /// "Save", and a checkmark once it has (the symbol replacing the word).
    @ViewBuilder
    private var saveLabel: some View {
        if isSaved {
            Image(systemName: "checkmark")
                .fontWeight(.semibold)
                .transition(.scale.combined(with: .opacity))
                .accessibilityLabel(Text(.jotSaved))
        } else {
            Text(.jotSave)
        }
    }

    // MARK: - The two fields

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Each field's block is what `keepInView` scrolls to.
            block(.from)
                .id(Field.from)
            connector
            block(.into)
                .id(Field.into)
            if from != nil, into != nil {
                details
                    .padding(.top, 14)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            } else if from == nil, fromQuery.isEmpty, !hintRetired {
                Text(.jotHint)
                    .font(.footnote)
                    .foregroundStyle(.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
                    .padding(.leading, titleColumn)
                    .transition(.opacity)
            }
        }
        .animation(Motion.standard, value: from == nil)
        .animation(Motion.standard, value: into == nil)
        .animation(Motion.standard, value: listenNotes)
    }

    /// The From and Into column, growing with the text so the words never clip.
    @ScaledMetric(relativeTo: .subheadline) private var labelWidth: CGFloat = 44
    /// How far above the text's baseline the star's centre sits: about half the lower case's height.
    @ScaledMetric(relativeTo: .body) private var starLift: CGFloat = 5
    /// Each field's row is at least 56pt, empty or filled, so Into never moves when From fills (art-bar
    /// rule 4); larger text makes it taller.
    private static let rowHeight: CGFloat = 56
    /// The star: 9pt, as a Booth option's is near this size, growing with the text to no more than 16.
    @ScaledMetric(relativeTo: .body) private var starSize: CGFloat = 9
    /// The star's gutter, Booth's 26pt (docs/design/booth.md, the star column): the title starts at its edge.
    private static let gutter: CGFloat = 26
    /// At accessibility sizes From and Into sit over their lines rather than beside them, so the song gets
    /// the sheet's width (at AX5 the word beside it left the key and BPM no room).
    private var labelsAbove: Bool { dynamicTypeSize.isAccessibilitySize }
    /// Where a field's text, a picked song's title and the words between the two start: the label and its
    /// gap (unless it's above), then the star's gutter.
    private var titleColumn: CGFloat { (labelsAbove ? 0 : labelWidth + 12) + Self.gutter }

    /// A field's block: its slot and, under it, its footnote (Listen's note with Try Again or Open Settings, or
    /// Matched by Shazam with Apple Music). What the sheet keeps in view and scrolls to as one (art-gaps.md, the
    /// gate, 2026-12-03, fix 2). `measuring`: the copy `keptFieldProbe` measures.
    private func block(_ field: Field, measuring: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            slot(field, measuring: measuring)
            listenFootnote(field, measuring: measuring)
                .padding(.leading, titleColumn)
        }
    }

    /// From or Into as one song line, as a Booth option is (docs/design/rows.md, 6): the word, the song's
    /// star in its key colour in the gutter (a hollow ring while the field is empty, gold while it has the
    /// focus or listens), then the field's text or the picked song, its key's code and BPM trailing. On the
    /// night, with no box; the line is still 56pt, so nothing moves when a song goes in.
    ///
    /// `measuring`: the empty or listening field as `FieldsOverResults` measures it (`keptFieldProbe`): a field that's
    /// off and bound to nothing, and Listen's glyph in place of its button, as tall as they are.
    @ViewBuilder
    private func slot(_ field: Field, measuring: Bool = false) -> some View {
        let pick = measuring ? nil : (field == .from ? from : into)
        let isListening = listeningSlot == field
        let isWaiting = listeningSlot != nil && !isListening
        let lift = starLift
        let label = Text(field == .from ? .jotFrom : .jotInto)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.ink2)
            .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
            if labelsAbove {
                // Room above Into, off the relation line or the arrow over it (the gate, 2026-12-02).
                label
                    .padding(.top, field == .into ? 12 : 0)
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if !labelsAbove {
                    label
                        .frame(width: labelWidth, alignment: .leading)
                        .padding(.trailing, 12)
                }
                JotStar(
                    color: pick.map { keyColor($0.song) },
                    isActive: pick == nil && (focus == field || isListening),
                    size: min(starSize, 16)
                )
                .frame(width: Self.gutter)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + lift }
                if let pick {
                    JotChip(pick: pick, label: field == .from ? .jotFrom : .jotInto, onClear: { clear(field) })
                        .id(pick.song.id)
                        .transition(chipTransition)
                } else if isListening {
                    listeningRow
                } else if measuring {
                    // A field of its own, off and unbound, so the line is as tall as the real one to the point (a
                    // Text in its place came out 1pt short at AX5).
                    TextField(text: .constant(""), prompt: Text(prompt(for: field))) {
                        Text(field == .from ? .jotFrom : .jotInto)
                    }
                    .textFieldStyle(.plain)
                    .font(.body)
                    .disabled(true)
                    .frame(minHeight: 44)
                    if JotListening.isAvailable {
                        listenGlyph
                            .padding(.leading, 12)
                            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + lift }
                    }
                } else {
                    TextField(text: field == .from ? $fromQuery : $intoQuery, prompt: Text(prompt(for: field))) {
                        Text(field == .from ? .jotFrom : .jotInto)
                    }
                    .textFieldStyle(.plain)
                    .font(.body)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.next)
                    #endif
                    .focused($focus, equals: field)
                    .onSubmit {
                        if field == .from, JotText.split(fromQuery) != nil {
                            split(fromQuery)
                        } else {
                            pickHighlighted(in: field)
                        }
                    }
                    #if os(macOS)
                    .onKeyPress(.downArrow) { moveHighlight(1, in: field) }
                    .onKeyPress(.upArrow) { moveHighlight(-1, in: field) }
                    #endif
                    // The field's label doesn't reach VoiceOver or Voice Control on iOS (the 1.1 walk): said again here.
                    .accessibilityLabel(Text(field == .from ? .jotFrom : .jotInto))
                    .accessibilityIdentifier(field == .from ? "jot.from" : "jot.into")
                    .frame(minHeight: 44)
                    if JotListening.isAvailable {
                        listenButton(field)
                            .padding(.leading, 12)
                            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + lift }
                    }
                }
            }
        }
        .frame(minHeight: Self.rowHeight)
        .opacity(isWaiting ? 0.5 : 1)
        .disabled(isWaiting)
        .animation(Motion.standard, value: listeningSlot)
    }

    /// The empty field's words: "Listen for the next song" in Into once From was heard.
    private func prompt(for field: Field) -> LocalizedStringResource {
        field == .into && from?.heard == true ? .listenNextPrompt : .jotPrompt
    }

    /// A heard pair's Into slides up into From after Save; any other pick fades in, as it always has.
    private var chipTransition: AnyTransition {
        guard isAdvancing, !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: .bottom).combined(with: .opacity),
            removal: .move(edge: .top).combined(with: .opacity)
        )
    }

    // MARK: - Listen

    /// Shazam's button, trailing in an empty field: Apple's own `shazam.logo`, in `ink`, not gold (Save is
    /// the sheet's gold).
    private func listenButton(_ field: Field) -> some View {
        Button {
            listen(in: field)
        } label: {
            listenGlyph
        }
        .buttonStyle(.plain)
        // The glyph's edge on the field's, where the songs' BPM ends in the rows below. Not at accessibility
        // sizes, where the glyph fills its room and the pull put it past the screen's edge (Jot at AX5,
        // 2026-11-28).
        .padding(.trailing, dynamicTypeSize.isAccessibilitySize ? 0 : -12)
        .accessibilityLabel(Text(.listenButtonSpoken))
        .help(Text(.listenButtonSpoken))
        .accessibilityFocused($listenFocus, equals: field)
        .accessibilityIdentifier(field == .from ? "jot.listen.from" : "jot.listen.into")
    }

    /// Listen's glyph in its 44pt target: the button's label, and the measured field's (`slot`).
    private var listenGlyph: some View {
        Image(systemName: "shazam.logo")
            .font(.title3)
            .foregroundStyle(Color.ink1)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
    }

    /// The field while it listens: the waveform (still with Reduce Motion), "Listening…", and Stop.
    private var listeningRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "waveform")
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: !reduceMotion)
                .accessibilityHidden(true)
            Text(.listenListening)
                .font(.body)
                .lineLimit(1)
                .accessibilityIdentifier("jot.listening")
            Spacer(minLength: 8)
            Button(action: stopListening) {
                Text(.listenStop)
                    .font(.body)
                    .padding(.vertical, 11)
                    .padding(.horizontal, 6)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(.ink2)
            .accessibilityIdentifier("jot.listen.stop")
        }
        .foregroundStyle(Color.ink1)
        .frame(minHeight: 44)
    }

    /// Under a field: "Matched by Shazam" with the Apple Music link while it holds a heard song (required for
    /// every match on Apple Music, DPLA 3.3.6(E)); else what the last Listen there said.
    ///
    /// `measuring`: for the measured copy, with no identifiers and buttons that do nothing.
    @ViewBuilder
    private func listenFootnote(_ field: Field, measuring: Bool = false) -> some View {
        let pick = field == .from ? from : into
        let side = field == .from ? "from" : "into"
        if let pick, pick.heard {
            ListenMatchedFootnote(side: measuring ? nil : side, appleMusicURL: pick.appleMusicURL)
                .transition(.opacity)
        } else if pick == nil, let note = listenNotes[field] {
            VStack(alignment: .leading, spacing: 0) {
                Text(message(for: note))
                    .foregroundStyle(.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                    .accessibilityIdentifier(measuring ? "" : "jot.listen.note.\(side)")
                switch note {
                case .noMatch:
                    footnoteButton(.listenTryAgain, id: measuring ? "" : "jot.listen.tryAgain") {
                        if !measuring { listen(in: field) }
                    }
                case .denied:
                    footnoteButton(settingsTitle, id: measuring ? "" : "jot.listen.openSettings") {
                        if !measuring { openSettings() }
                    }
                case .offline, .same:
                    Spacer().frame(height: 6)
                }
            }
            .font(.footnote)
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
        }
    }

    /// A `goldText` link under a footnote (Try Again, Open Settings), its 44pt target from padding.
    private func footnoteButton(
        _ title: LocalizedStringResource, id: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            // Hugging its word: a full-width target is mostly background, and the audit's contrast reading
            // of it failed on iPad.
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 13)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.goldText)
        .accessibilityIdentifier(id)
    }

    private func message(for note: ListenNote) -> LocalizedStringResource {
        switch note {
        case .noMatch: .listenNoMatch
        case .offline: .listenOffline
        case .denied: .listenDenied
        case let .same(title): .listenSame(title)
        }
    }

    private var settingsTitle: LocalizedStringResource {
        #if os(iOS)
        .listenOpenSettings
        #else
        .listenOpenSystemSettings
        #endif
    }

    private func openSettings() {
        #if os(iOS)
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        #else
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            openURL(url)
        }
        #endif
    }

    /// Both songs came from Listen: the pair saves as Heard.
    private var savesAsHeard: Bool {
        from?.heard == true && into?.heard == true
    }

    /// Listens in `field`: clears what was typed there, dims the other field, and fills this one with the
    /// song Shazam names, or says why not. A refused microphone says so without listening.
    private func listen(in field: Field) {
        guard listeningSlot == nil else { return }
        let listener = JotListening.listener(library: library.songs)
        if field == .from { fromQuery = "" } else { intoQuery = "" }
        guard !listener.isDenied else {
            listenNotes[field] = .denied
            return
        }
        listenNotes[field] = nil
        focus = nil
        listeningSlot = field
        AccessibilityNotification.Announcement(String(localized: .listenListening)).post()
        listenTask = Task { @MainActor in
            let outcome = await listener.listen()
            var heard: HeardSong?
            if case let .matched(match) = outcome {
                heard = await JotListening.resolve(match, library: library.songs, appleMusic: appleMusic)
            }
            guard !Task.isCancelled else { return }
            finishListening(in: field, outcome: outcome, heard: heard)
        }
    }

    /// Focuses a field that's coming back in this update (the listening row leaving): focus set in the same
    /// update found no field to take it, so it's asked for a moment later, if the field is still empty.
    private func focusWhenBack(_ field: Field) {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard listeningSlot == nil, (field == .from ? from : into) == nil else { return }
            focus = field
        }
    }

    /// Stop: the field goes back to how it was.
    private func stopListening() {
        listenTask?.cancel()
        listenTask = nil
        listeningSlot = nil
    }

    private func finishListening(in field: Field, outcome: ListenOutcome, heard: HeardSong?) {
        listenTask = nil
        listeningSlot = nil
        switch outcome {
        case .matched:
            guard let heard else { return }
            let pick = JotPick(
                song: heard.song, source: heard.isInLibrary ? .library : .appleMusic, heard: true,
                appleMusicURL: heard.appleMusicURL
            )
            if let other = field == .from ? into : from, other.isSame(as: pick) {
                listenNotes[field] = .same(other.song.display.title)
                AccessibilityNotification.Announcement(String(localized: .listenSame(other.song.display.title))).post()
                return
            }
            #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
            AccessibilityNotification.Announcement(
                String(localized: .listenSpokenMatched(pick.song.display.title, pick.song.display.artists))
            ).post()
            withAnimation(Motion.standard.current) {
                if field == .from { from = pick } else { into = pick }
                listenNotes[field] = nil
            }
            // No keyboard at a party: Into's Listen is next, or Save.
            focus = nil
            if field == .from, into == nil { listenFocus = .into }
        case .noMatch:
            listenNotes[field] = .noMatch
            focusWhenBack(field)
        case .offline:
            listenNotes[field] = .offline
            focusWhenBack(field)
        case .denied:
            listenNotes[field] = .denied
        case .cancelled:
            break
        }
    }

    /// Between the fields (docs/design/rows.md, 6): a small down arrow in the stars' gutter and, once both
    /// songs are in, how they relate in words under From's title column ("Relative, +0.8%"), where the
    /// key-colour connector and its chips were. Swap stays trailing. From's footnote is above them, in From's
    /// block (`block`).
    private var connector: some View {
        let both = from != nil && into != nil
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Image(systemName: "arrow.down")
                    .font(.footnote.weight(.semibold))
                    .imageScale(.small)
                    .foregroundStyle(Color.ink2)
                    // Kept to the gutter it marks: at AX5 it grew into the words beside it.
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .frame(width: Self.gutter)
                    .padding(.leading, labelsAbove ? 0 : labelWidth + 12)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    if let from, let into, !from.isSame(as: into) {
                        // How the pair mixes, in the picker's words (Relative, +6%), right where the hop is.
                        RelationWords(from: from.song, to: into.song, wraps: true, toKey: toKey)
                            .transition(.opacity)
                    }
                    if savesAsHeard {
                        Label {
                            Text(.listenSavesAsHeard)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "ear")
                        }
                        .font(.footnote)
                        .foregroundStyle(.ink2)
                        .padding(.vertical, 4)
                        .transition(.opacity)
                        .accessibilityIdentifier("jot.listen.savesAsHeard")
                    }
                }
                Spacer(minLength: 8)
                Button {
                    swap()
                } label: {
                    Label { Text(.jotSwap) } icon: { Image(systemName: "arrow.up.arrow.down") }
                        .labelStyle(.iconOnly)
                        .font(.footnote.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.ink2)
                // On the margin, as Clear is; not at accessibility sizes, where the glyph fills its room.
                .padding(.trailing, labelsAbove ? 0 : -12)
                .disabled((from == nil && into == nil && fromQuery.isEmpty && intoQuery.isEmpty) || listeningSlot != nil)
                .help(Text(.jotSwap))
            }
            .frame(minHeight: 28)
        }
        .animation(Motion.standard, value: both)
    }

    private func keyColor(_ song: Song?) -> Color {
        guard let key = song?.effectiveKey else { return .ink3 }
        return KeyPalette.color(key, scheme: colorScheme)
    }

    /// Into's key for this hop, and Mashup.
    @ViewBuilder
    private var pairOptions: some View {
        if let into {
            JotKeyMenu(song: into.song, key: $toKey)
                .fixedSize()
        }
        Toggle(isOn: $isMashup) {
            Label { Text(.jotMashup) } icon: { Image(systemName: "square.on.square") }
        }
        .toggleStyle(JotWordToggleStyle())
        .fixedSize()
        .accessibilityIdentifier("jot.mashup")
    }

    /// What the mix check says about the pair as it would be played (Into's key for this hop counts as the
    /// key shift), for the line under the hop. Nil once the pair is saved (proven), and when neither song's
    /// tempo nor key is known.
    private var mixCheck: (result: MixCheckResult, from: Song, into: Song)? {
        guard let from, let into, !from.isSame(as: into) else { return nil }
        var context = library.mixContext
        context.toKey = toKey == into.song.effectiveKey ? nil : toKey
        let result = MixCheck.check(from: from.song, to: into.song, context: context)
        guard result.band != .proven, result.band != .unknown else { return nil }
        return (result, from.song, into.song)
    }

    /// The note's placeholder: a heard pair's dated note ("Heard Nov 18"), saved as it is if nothing's typed.
    private var notePrompt: LocalizedStringResource {
        savesAsHeard ? .listenHeardNote(Date().formatted(.dateTime.month(.abbreviated).day())) : .jotNotePrompt
    }

    /// A rating, Into's key and Mashup as words, and a note in the system's own field, once both songs are
    /// in, under the mix check's line (docs/design/rows.md, 6).
    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let mixCheck {
                // The sheet has room for up to three lines of reason clauses.
                MixCheckSummary(result: mixCheck.result, from: mixCheck.from, to: mixCheck.into, lines: 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("jot.mixCheck")
            }
            // The rating, Into's key and Mashup share one line where they fit, then the key and Mashup a line
            // under the rating, then a line each. Their words never break ("Mashu / p" at AX1): each keeps its
            // own width, and the star and the space give way.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) {
                    RatingStar(rating: rating) { rating = $0 }
                    Spacer(minLength: 0)
                    pairOptions
                }
                VStack(alignment: .leading, spacing: 4) {
                    RatingStar(rating: rating) { rating = $0 }
                    HStack(spacing: 20) {
                        pairOptions
                        Spacer(minLength: 0)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    RatingStar(rating: rating) { rating = $0 }
                    pairOptions
                }
            }
            TextField(text: $notes, prompt: Text(notePrompt), axis: .vertical) {
                Text(.jotNotePrompt)
            }
            .textFieldStyle(.roundedBorder)
            .lineLimit(1...4)
            .focused($focus, equals: .notes)
            .onSubmit(save)
            // A growing field drops its label: VoiceOver and Voice Control had only the placeholder, and nothing
            // once a note was typed.
            .accessibilityLabel(Text(.songSectionNotes))
            .accessibilityIdentifier("jot.notes")
            .id(Field.notes)
        }
    }

    // MARK: - Results

    private func results(_ rows: [JotRow]) -> some View {
        ScrollViewReader { proxy in
            List {
                if let header = header(for: activeSlot), !rows.isEmpty {
                    Section {
                        rowList(rows)
                    } header: {
                        Text(header)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.ink2)
                            .textCase(nil)
                            .nightListHeader()
                    }
                } else {
                    rowList(rows)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color.nightNavy)
            .scrollDismissesKeyboard(.interactively)
            .disabled(listeningSlot != nil)
            .onChange(of: highlight) { _, index in
                if rows.indices.contains(index) { proxy.scrollTo(rows[index].id) }
            }
        }
    }

    private func rowList(_ rows: [JotRow]) -> some View {
        // While Apple Music looks, a quiet row holds the place its songs will take, above the song as typed:
        // otherwise "Not in your library yet" is all there is for a second (the 2026-11-24 walk).
        let waitAt = isSearchingCatalog ? (rows.firstIndex(where: \.isTypedOrIdea) ?? rows.count) : nil
        return Group {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index == waitAt { catalogWaitingRow }
                JotRowView(row: row, reference: activeSlot == .into ? from?.song : nil, isHighlighted: isHighlighted(index)) {
                    take(row)
                }
                .listRowBackground(isHighlighted(index) ? Color.surface3 : Color.clear)
                #if os(iOS)
                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                #endif
                .listRowSeparatorTint(.hairline)
            }
            if waitAt == rows.count { catalogWaitingRow }
        }
    }

    /// Whether Apple Music's search for what's typed hasn't answered yet (`searchCatalog`'s own test).
    private var isSearchingCatalog: Bool {
        let query = activeQuery
        guard query.count >= 2, let slot = activeSlot, !(slot == .from && JotText.split(query) != nil) else { return false }
        return catalog.query != query
    }

    /// "Apple Music" with a small spinner where its songs will come, in the rows' shape. Not a row to pick.
    private var catalogWaitingRow: some View {
        HStack(spacing: 12) {
            ProgressView()
                .controlSize(.small)
                .frame(width: 40, height: 40)
            Text(.jotAppleMusic)
                .font(.subheadline)
                .foregroundStyle(.ink2)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .accessibilityElement(children: .combine)
        .listRowBackground(Color.clear)
        #if os(iOS)
        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
        #endif
        .listRowSeparatorTint(.hairline)
        .transition(.opacity)
        .accessibilityIdentifier("jot.catalogWaiting")
    }

    private func isHighlighted(_ index: Int) -> Bool {
        #if os(macOS)
        highlight == index
        #else
        false
        #endif
    }

    private func header(for slot: Field?) -> LocalizedStringResource? {
        guard let slot else { return nil }
        let query = (slot == .from ? fromQuery : intoQuery).trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty, slot == .into, from != nil { return .pickerSectionBest }
        if query.isEmpty { return .jotRecent }
        return nil
    }

    /// What the active field offers: the library's matches, then the song as typed, then (in From, with
    /// nothing to pair it with yet) keeping the text as an idea. Empty, From shows the newest songs and Into
    /// the best matches for From.
    private func rows(for slot: Field?) -> [JotRow] {
        guard let slot else { return [] }
        let other = slot == .from ? into : from
        let query = (slot == .from ? fromQuery : intoQuery).trimmingCharacters(in: .whitespacesAndNewlines)
        // A line that links two songs is about to split; it isn't a song to search for.
        if slot == .from, JotText.split(query) != nil { return [] }
        if query.isEmpty {
            // Each is a sort of the whole library, so it's worked out once per library change
            // (`LibraryModel.songs(_:)`), not on every redraw. Recent keeps two more than a list shows, for
            // the songs it leaves out.
            if slot == .from, let playing, playing.song.id != into?.song.id {
                let recent = library.songs(.newest(count: 14))
                    .filter { $0.id != playing.song.id && $0.id != other?.song.id }
                return [.playing(playing)] + recent.prefix(11).map { JotRow.song($0) }
            }
            if slot == .into, let base = from?.song, !(from?.isNew ?? true) {
                return library.songs(.next(after: base, count: 12)).map { JotRow.song($0) }
            }
            let recent = library.songs(.newest(count: 14))
            return recent.filter { $0.id != other?.song.id }.prefix(12).map { JotRow.song($0) }
        }
        // The notes matcher's sure match and near ones first ("wasted tiesto" is Wasted by Tiësto), then Go to
        // Song's results by title and artist.
        let noted = libraryMatches(query)
        let searched = GoToSongSearch.results(library.songs, query: query)
        var seen: Set<String> = []
        var rows = (noted + searched)
            .filter { $0.id != other?.song.id && seen.insert($0.id).inserted }
            .prefix(8)
            .map { JotRow.song($0) }
        let typed = JotText.song(from: query)
        let exact = rows.contains { row in
            guard case let .song(song) = row else { return false }
            return TextNormalizer.normalize(song.title) == TextNormalizer.normalize(typed.title)
        }
        if catalog.query == query {
            // Songs he already has show once, from the library, above.
            let inLibrary = Set(library.songs.compactMap(\.appleMusicId))
            let taken = other?.song.appleMusicId
            rows += catalog.results
                .filter { !inLibrary.contains($0.appleMusicId) && $0.appleMusicId != taken }
                .prefix(6)
                .map { JotRow.catalog($0) }
        }
        if !exact { rows.append(.typed(title: typed.title, artist: typed.artist)) }
        if slot == .from, into == nil, intoQuery.isEmpty { rows.append(.idea(query)) }
        return rows
    }

    // MARK: - Apple Music

    #if os(iOS)
    /// Apple Music's now playing, as the library's song when he has it.
    private func findNowPlaying() async {
        guard let candidate = await appleMusic.nowPlaying() else { return }
        if let have = library.songs.first(where: { $0.appleMusicId == candidate.appleMusicId }) {
            playing = JotPick(song: have, source: .library)
        } else {
            playing = JotPick(song: Song(candidate: candidate, origin: SongOrigin(kind: .search)), source: .appleMusic)
        }
    }
    #endif

    private var activeQuery: String {
        guard let slot = activeSlot else { return "" }
        return (slot == .from ? fromQuery : intoQuery).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// What the catalog search is for: the field, the text and, in Into, the From song it's ranked by.
    private var catalogKey: String {
        activeSlot == .into ? "into|\(from?.song.id ?? "")|\(activeQuery)" : "from|\(activeQuery)"
    }

    /// In Into, what the From song says about the results: its genre families (`IntoContext`). Empty in From,
    /// or with nothing in From.
    private var intoContext: IntoContext {
        guard activeSlot == .into, let base = from?.song else { return IntoContext(families: []) }
        let linked = (library.graph.outEdges(base.id).map(\.to) + library.graph.inEdges(base.id).map(\.from))
            .compactMap { library.song($0) }
        return IntoContext(from: base, linked: linked)
    }

    private func searchCatalog() async {
        let query = activeQuery
        guard query.count >= 2, activeSlot != nil, !(activeSlot == .from && JotText.split(query) != nil) else {
            if !catalog.results.isEmpty { catalog = ("", []) }
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        // In Into, the From song's genre puts its kind of music first: typing "Opus" out of a progressive
        // house track lists Eric Prydz's before the classical Opuses. A fuller page (the service's limit, still
        // one request) gives the family more to choose from.
        let context = intoContext
        let results = (try? await appleMusic.search(query, limit: context.isEmpty ? 12 : 25)) ?? []
        guard !Task.isCancelled else { return }
        // The web's matcher orders them, so "peggy gou nanana" puts Nanana first, not the search's top hit.
        catalog = (query, CatalogMatcher.rank(query, results, context: context).map(\.candidate))
    }

    // MARK: - Picking

    private func take(_ row: JotRow) {
        guard let slot = activeSlot else { return }
        switch row {
        case let .song(song):
            fill(slot, with: JotPick(song: song, source: .library))
        case let .catalog(candidate):
            let song = Song(candidate: candidate, origin: SongOrigin(kind: .search, raw: activeQuery))
            fill(slot, with: JotPick(song: song, source: .appleMusic))
        case let .playing(pick):
            fill(slot, with: pick)
        case let .typed(title, artist):
            let song = Song(
                id: SongID.local(), title: title, artist: artist,
                origin: SongOrigin(kind: .manual, raw: slot == .from ? fromQuery : intoQuery)
            )
            fill(slot, with: JotPick(song: song, source: .typed))
        case let .idea(text):
            if actions.newIdea(text: text) != nil {
                confirmAndLeave()
            }
        }
    }

    private func fill(_ slot: Field, with pick: JotPick) {
        Haptics.selection()
        withAnimation(Motion.standard.current) {
            if slot == .from {
                from = pick
                fromQuery = ""
            } else {
                into = pick
                intoQuery = ""
            }
        }
        focus = from == nil ? .from : (into == nil ? .into : .notes)
    }

    private func clear(_ slot: Field) {
        withAnimation(Motion.standard.current) {
            if slot == .from { from = nil } else { into = nil }
            listenNotes[slot] = nil
        }
        focus = slot
    }

    private func swap() {
        withAnimation(Motion.standard.current) {
            (from, into) = (into, from)
            (fromQuery, intoQuery) = (intoQuery, fromQuery)
        }
    }

    private func pickHighlighted(in slot: Field) {
        let rows = rows(for: slot)
        guard !rows.isEmpty else { return }
        let index = rows.indices.contains(highlight) ? highlight : 0
        // Return never keeps a bare word as an idea by accident: it takes a song, or the song as typed.
        if case .idea = rows[index], let firstSong = rows.firstIndex(where: { if case .idea = $0 { false } else { true } }) {
            take(rows[firstSong])
        } else {
            take(rows[index])
        }
    }

    #if os(macOS)
    private func moveHighlight(_ step: Int, in slot: Field) -> KeyPress.Result {
        let count = rows(for: slot).count
        guard count > 0 else { return .ignored }
        highlight = min(max(highlight + step, 0), count - 1)
        return .handled
    }
    #endif

    /// Notes grammar in From: "Ritual > Saving Up" moves "Saving Up" to Into (and a mashup's `x` turns
    /// Mashup on), as soon as there's text after the separator.
    private func split(_ text: String) {
        guard from == nil, into == nil else { return }
        guard let parts = JotText.split(text) else { return }
        isMashup = parts.isMashup
        if parts.rating > 0 { rating = parts.rating }
        if let key = parts.toKey { toKey = key }
        fromQuery = parts.from
        intoQuery = parts.into
        if let song = autoPick(parts.from) {
            from = JotPick(song: song, source: .library)
            fromQuery = ""
        }
        // A whole line from his notes can fill both: Into too, when the library is sure of it.
        if parts.into.count > 2, let song = autoPick(parts.into), song.id != from?.song.id {
            into = JotPick(song: song, source: .library)
            intoQuery = ""
        }
        focus = from == nil ? .from : (into == nil ? .into : nil)
    }

    /// The notes matcher over the library, for text that mixes title and artist ("wasted tiesto"), which
    /// Go to Song's search, matching one field at a time, misses. The library's own, built when first asked
    /// after the library changes (`LibraryModel.noteMatching`), so a change while nothing is typed costs
    /// nothing here.
    private var matcher: NoteMatching {
        library.noteMatching
    }

    /// The library songs the notes matcher finds for text: its sure match, then its near ones.
    private func libraryMatches(_ text: String) -> [Song] {
        guard let ref = NotesParser.parse(text).refs.first else { return [] }
        let match = matcher.libraryMatch(for: ref)
        return (match.song.map { [$0] } ?? []) + match.candidates
    }

    /// A song the text names without doubt: the notes matcher's sure match, the only search result, or one
    /// whose title is exactly the text.
    private func autoPick(_ text: String) -> Song? {
        if let ref = NotesParser.parse(text).refs.first, let sure = matcher.libraryMatch(for: ref).song { return sure }
        let matches = GoToSongSearch.results(library.songs, query: text)
        if matches.count == 1 { return matches[0] }
        let typed = TextNormalizer.normalize(JotText.song(from: text).title)
        let exact = matches.filter { TextNormalizer.normalize($0.title) == typed }
        return exact.count == 1 ? exact[0] : nil
    }

    private func start() {
        guard !didStart else { return }
        didStart = true
        if let id = request.fromSongID, let song = library.song(id) {
            from = JotPick(song: song, source: .library)
            if let toID = request.toSongID, toID != id, let next = library.song(toID) {
                // Try Next: both songs are in, so the rating and the note are next.
                into = JotPick(song: next, source: .library)
                focus = nil
            } else {
                focus = .into
            }
        } else {
            focus = .from
        }
        if let text = request.text, from == nil {
            fromQuery = text
        }
        #if DEBUG
        // For the store screenshots: `-StarhopJotRating <0-5>`, `-StarhopJotNote <text>`, and
        // `-StarhopJotFocus notes` to put the cursor in the note once the typed pair has split.
        if let value = DebugFlags.double("StarhopJotRating") { rating = max(0, min(5, Int(value))) }
        if let note = DebugFlags.string("StarhopJotNote") { notes = note }
        if DebugFlags.string("StarhopJotFocus") == "notes" {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(1500))
                focus = .notes
            }
        }
        #endif
        // starhop://listen, the Listen quick action and control: From is listening as the sheet opens.
        if request.listens, from == nil {
            listen(in: .from)
        }
    }

    // MARK: - Saving

    /// Saves the pair. Both heard with Listen: as Heard, from Shazam, with the dated note if none was typed,
    /// and the sheet stays for the next song. Otherwise as Jot always has, and the sheet closes.
    private func save() {
        guard canSave, let from, let into else { return }
        // Asked as Jot opened (`AppModel.requestJot`), and again for each save: Listen saves A to B, then B to C,
        // without leaving. A pair already saved only gets the new words.
        let kind: TransitionKind = isMashup ? .mashup : .transition
        let allowed = from.isNew || into.isNew ? proGate(.newTransition)
            : proGate.allowsTransition(from: from.song.id, to: into.song.id, kind: kind)
        guard allowed else { return }
        let heard = savesAsHeard
        let typed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = actions.jot(
            from: from.end, to: into.end, kind: kind, rating: rating,
            notes: heard && typed.isEmpty ? JotListening.heardNote() : notes,
            toKey: toKey == into.song.effectiveKey ? nil : toKey,
            status: heard ? .heard : nil, source: heard ? .shazam : .manual
        )
        guard let saved else { return }
        if heard {
            confirmAndListenOn(saved, into: into)
        } else {
            confirmAndLeave()
        }
    }

    /// After a heard pair: Save's checkmark, then Into slides up into From (Booth's Mixed In motion, a
    /// crossfade with Reduce Motion) and Into waits for the next song. A, then B, then C saves A to B, then
    /// B to C, without leaving the sheet.
    private func confirmAndListenOn(_ saved: StarhopCore.Transition, into: JotPick) {
        hintRetired = true
        withAnimation(reduceMotion ? nil : Motion.standard.current) { isSaved = true }
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            // Into as the library has it now (it may have just been added, or landed on a song he had).
            let landed = [saved.to, saved.from].compactMap { library.song($0) }.first { song in
                song.id == into.song.id || (song.appleMusicId != nil && song.appleMusicId == into.song.appleMusicId)
                    || TextNormalizer.normalize(song.title) == TextNormalizer.normalize(into.song.title)
            }
            let next = JotPick(
                song: landed ?? into.song, source: landed == nil ? into.source : .library, heard: true,
                appleMusicURL: into.appleMusicURL
            )
            isAdvancing = true
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.4)) {
                from = next
                self.into = nil
                notes = ""
                rating = 0
                toKey = nil
                isMashup = false
                isSaved = false
                listenNotes = [:]
            }
            focus = nil
            listenFocus = .into
            try? await Task.sleep(for: .milliseconds(450))
            isAdvancing = false
        }
    }

    /// Save's checkmark and a success tap, then the sheet goes half a second later (with Reduce Motion, the
    /// same without the symbol's animation).
    private func confirmAndLeave() {
        hintRetired = true
        withAnimation(reduceMotion ? nil : Motion.standard.current) { isSaved = true }
        // The checkmark is seen, not heard: VoiceOver says so before the sheet goes.
        AccessibilityNotification.Announcement(String(localized: .jotSaved)).post()
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            dismiss()
        }
    }
}

// MARK: - Picks and rows

/// A song chosen for one end of a jot: from the library, or new (typed, or found on Apple Music).
struct JotPick: Hashable {
    enum Source: Hashable {
        case library
        case appleMusic
        case typed
    }

    let song: Song
    let source: Source
    /// Named by Shazam (Listen): the field shows "Matched by Shazam", and a pair both heard saves as Heard.
    var heard = false
    /// The song's page in Apple Music, for a heard song that's there (DPLA 3.3.6(E)).
    var appleMusicURL: URL?

    var isNew: Bool {
        source != .library
    }

    var end: LibraryActions.JotEnd {
        isNew ? .new(song) : .library(song.id)
    }

    /// Two picks are the same song when they're the same library song, or new songs with the same title and
    /// artist (the second would land on the first).
    func isSame(as other: JotPick) -> Bool {
        if song.id == other.song.id { return true }
        guard isNew || other.isNew else { return false }
        return TextNormalizer.normalize(song.title) == TextNormalizer.normalize(other.song.title)
            && TextNormalizer.normalize(song.artist) == TextNormalizer.normalize(other.song.artist)
    }
}

enum JotRow: Identifiable, Hashable {
    case song(Song)
    case catalog(CatalogCandidate)
    /// What Apple Music is playing now.
    case playing(JotPick)
    case typed(title: String, artist: String)
    case idea(String)

    /// The song as typed, or the text kept as an idea: the rows after the songs.
    var isTypedOrIdea: Bool {
        switch self {
        case .typed, .idea: true
        default: false
        }
    }

    var id: String {
        switch self {
        case let .song(song): "song." + song.id
        case let .catalog(candidate): "am." + candidate.appleMusicId
        case let .playing(pick): "playing." + pick.song.id
        case let .typed(title, artist): "typed." + title + "." + artist
        case let .idea(text): "idea." + text
        }
    }
}

/// The text side of Jot: a song typed as "Title - Artist", and a line in the notes grammar.
enum JotText {
    /// "Ritual - Tiësto" is Ritual by Tiësto, as the notes parser reads a line ("Title - Artist"); text with
    /// no dash is all title.
    static func song(from text: String) -> (title: String, artist: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let ref = NotesParser.parse(trimmed).refs.first
        if let title = ref?.titleHint, !title.isEmpty, let artist = ref?.artistHint, !artist.isEmpty {
            return (title, artist)
        }
        return (trimmed, "")
    }

    struct Split: Hashable {
        let from: String
        let into: String
        let isMashup: Bool
        let rating: Int
        /// "in Gflat": the key Into is played in.
        let toKey: MusicalKey?
    }

    /// One line that links two songs ("Ritual > Saving Up", "A → B 🔥🔥", "A x B"), split into its two
    /// songs' text; nil when it doesn't link two yet.
    static func split(_ text: String) -> Split? {
        let parsed = NotesParser.parse(text)
        guard let link = parsed.links.first, let from = parsed.ref(link.from), let into = parsed.ref(link.to) else {
            return nil
        }
        // The second song's text without its "in Gflat": the key is kept apart, not searched for.
        let intoText = into.query.isEmpty ? into.raw : into.query
        return Split(
            from: from.raw, into: link.playedKey == nil ? into.raw : intoText, isMashup: link.kind == .mashup,
            rating: link.rating, toKey: link.playedKey
        )
    }
}

/// A picked song in its field, after its star (docs/design/rows.md, 6): the title (17 semibold) over the
/// artists (14, `ink2`), then a library song's key code and BPM trailing on the title's line, as every
/// song row has them, and Clear. No art and no box: the field's star is the song.
///
/// Below accessibility sizes it's one line, as it always was: the title and the artists each end in "…" where
/// they're long (N8, nick-ledger.md). At accessibility sizes the title wraps whole and the artists take two lines
/// or none (docs/design/listen.md, Jot's chips; docs/design/whole-names.md, N8): the names get the line's whole
/// width beside Clear, and the key and BPM go under them.
private struct JotChip: View {
    let pick: JotPick
    /// "From" or "Into", for VoiceOver: the song reads as "From, Wasted", and Clear stays its own button.
    let label: LocalizedStringResource
    let onClear: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var artistSize: CGFloat = 14
    /// Where Clear's centre sits above the title's baseline, so it lines up with the title, not the artists.
    @ScaledMetric(relativeTo: .body) private var clearLift: CGFloat = 5

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            stacked(spacing: 6)
                .padding(.vertical, 8)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                names(.oneLine)
                Spacer(minLength: 0)
                facts
                clear
            }
        }
    }

    /// The names over the key and BPM, a line of words from the title's edge, beside Clear.
    private func stacked(spacing: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: spacing) {
                names(.whole)
                    .fixedSize(horizontal: false, vertical: true)
                if !pick.isNew {
                    SongFactsLine(song: pick.song)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            clear
        }
    }

    private enum NamesLayout {
        /// The title and the artists one line each, beside the key and BPM, ending in "…".
        case oneLine
        /// The title whole over the artists in two lines or none.
        case whole
    }

    private func names(_ layout: NamesLayout) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            switch layout {
            case .oneLine:
                Text(verbatim: pick.song.display.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Text(verbatim: credit[0])
                    .font(.system(size: artistSize))
                    .foregroundStyle(.ink2)
                    .lineLimit(1)
            case .whole:
                WholeTitle(pick.song.display.title, weight: .semibold)
                WholeCredit(candidates: credit, font: .system(size: artistSize))
                    .foregroundStyle(.ink2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(label))
        // A library song's key and BPM too, as the line shows them (they're hidden themselves).
        .accessibilityValue(Text(verbatim: ([pick.song.display.title, pick.song.display.artists]
            + (pick.isNew ? [] : [
                KeyName.accessibilityLabel(pick.song.effectiveKey), BPMText.accessibilityLabel(pick.song.effectiveBPM),
            ])).joined(separator: ", ")))
    }

    /// The line under the title: the artists, or for a song typed in, "New song by …", then "New song" where the
    /// first won't fit whole (accessibility sizes); below them the first, ending in "…".
    private var credit: [String] {
        guard pick.source == .typed else { return [pick.song.display.artists] }
        if pick.song.artist.isEmpty { return [String(localized: .jotNewSongBadge)] }
        return [String(localized: .jotNewSongBy(pick.song.display.artists)), String(localized: .jotNewSongBadge)]
    }

    @ViewBuilder
    private var facts: some View {
        if !pick.isNew {
            SongRowFacts(song: pick.song)
                .fixedSize()
                .accessibilityHidden(true)
        }
    }

    private var clear: some View {
        let lift = clearLift
        return Button(action: onClear) {
            Image(systemName: "xmark.circle.fill")
                .font(.body)
                .foregroundStyle(.ink3)
                .frame(minWidth: 32, minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Its glyph on the margin; at accessibility sizes the glyph outgrows the 32pt room, and the pull
        // would put it past the screen's edge (Jot at AX5, 2026-11-28).
        .padding(.trailing, dynamicTypeSize.isAccessibilitySize ? 0 : -7)
        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + lift }
        .accessibilityLabel(Text(.jotClear))
    }
}

/// A song in Jot's lists: the art, the names, then the key's code and BPM trailing. Below accessibility sizes
/// each line is one line, ending in "…" where it's long (N8, nick-ledger.md). At accessibility sizes the code
/// and BPM go under the names, which wrap, as in the Library's rows: beside them the names were left as "…"
/// (Jot at AX5, 2026-11-28); the title wraps whole and the second line takes two lines or none
/// (docs/design/whole-names.md, N8). Into's relation to From always takes a line of its own, after the facts
/// where they go under the names (the gate, 2026-12-02).
private struct JotRowView: View {
    let row: JotRow
    /// From, when this is Into's list: the chips say how each song mixes after it.
    let reference: Song?
    let isHighlighted: Bool
    let onPick: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var stacked: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        Button(action: onPick) {
            HStack(alignment: stacked ? .top : .center, spacing: 12) {
                leading
                if stacked {
                    whole
                    Spacer(minLength: 0)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        title
                        subtitle
                        relation
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    trailing
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
            .foregroundStyle(Color.primary)
        }
        .buttonStyle(.plain)
        // Voice Control answers to the row's first line, not everything it reads.
        .accessibilityInputLabels([inputName])
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .accessibilityIdentifier("jot.row.\(row.id)")
    }

    /// At accessibility sizes: the names whole, then the key and BPM as a line of words, then Into's relation.
    private var whole: some View {
        VStack(alignment: .leading, spacing: 2) {
            wholeTitle
            wholeSubtitle
            factsLine
                .padding(.top, 2)
            relation
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// In Into's list, how the song mixes after From, on a line of its own in whole clauses.
    @ViewBuilder
    private var relation: some View {
        if let reference, case let .song(song) = row {
            RelationWords(from: reference, to: song, wraps: stacked, wholeClauses: true)
        }
    }

    /// The key and BPM, or what stands for them, as a line of words under the names.
    @ViewBuilder
    private var factsLine: some View {
        switch row {
        case let .song(song):
            SongFactsLine(song: song)
        case .catalog:
            trailing
        case let .playing(pick):
            KeyBadge(pick.song.effectiveKey, size: .small, songID: pick.song.id, inLine: true)
        case .typed, .idea:
            EmptyView()
        }
    }

    /// The row's first line, as words.
    private var inputName: Text {
        switch row {
        case let .song(song): Text(verbatim: song.display.title)
        case let .catalog(candidate): Text(verbatim: candidate.title)
        case let .playing(pick): Text(verbatim: pick.song.display.title)
        case let .typed(title, _): Text(.jotAddTyped(title))
        case let .idea(text): Text(.jotKeepAsIdea(text))
        }
    }

    @ViewBuilder
    private var leading: some View {
        switch row {
        case let .song(song):
            ArtworkView(template: song.artworkURL, size: 40, key: song.effectiveKey, cornerRadius: 6)
        case let .catalog(candidate):
            ArtworkView(template: candidate.artworkURL, size: 40, key: nil, cornerRadius: 6)
        case let .playing(pick):
            ArtworkView(template: pick.song.artworkURL, size: 40, key: pick.song.effectiveKey, cornerRadius: 6)
        case .typed:
            glyph("plus")
        case .idea:
            glyph("lightbulb")
        }
    }

    /// Add's plus or the idea's bulb in the art's place, on the night with no tile (rows.md, rule 16).
    private func glyph(_ name: String) -> some View {
        Image(systemName: name)
            .font(.body.weight(.semibold))
            .foregroundStyle(.goldText)
            .frame(width: 40, height: 40)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var title: some View {
        switch row {
        case let .song(song):
            Text(verbatim: song.display.title).font(.body)
        case let .catalog(candidate):
            Text(verbatim: candidate.title).font(.body)
        case let .playing(pick):
            Text(verbatim: pick.song.display.title).font(.body.weight(.semibold))
        case let .typed(title, _):
            Text(.jotAddTyped(title)).font(.body)
        case let .idea(text):
            Text(.jotKeepAsIdea(text)).font(.body)
        }
    }

    @ViewBuilder
    private var subtitle: some View {
        switch row {
        case let .song(song):
            Text(verbatim: song.display.artists)
                .font(.subheadline)
                .foregroundStyle(.ink2)
        case let .catalog(candidate):
            Text(verbatim: candidate.artist)
                .font(.subheadline)
                .foregroundStyle(.ink2)
        case let .playing(pick):
            Label {
                Text(.jotNowPlaying(pick.song.display.artists))
            } icon: {
                Image(systemName: "waveform")
                    .symbolEffect(.variableColor.iterative, options: .repeating)
            }
            .font(.subheadline)
            .foregroundStyle(.goldText)
        case let .typed(_, artist):
            Text(artist.isEmpty ? .jotTypedSubtitle : .jotTypedSubtitleBy(artist))
                .font(.subheadline)
                .foregroundStyle(.ink2)
        case .idea:
            Text(.jotIdeaSubtitle)
                .font(.subheadline)
                .foregroundStyle(.ink2)
        }
    }

    /// The first line as `title` has it, whole: every line it needs.
    private var wholeTitle: some View {
        switch row {
        case let .song(song): WholeTitle(song.display.title)
        case let .catalog(candidate): WholeTitle(candidate.title)
        case let .playing(pick): WholeTitle(pick.song.display.title, weight: .semibold)
        case let .typed(title, _): WholeTitle(String(localized: .jotAddTyped(title)))
        case let .idea(text): WholeTitle(String(localized: .jotKeepAsIdea(text)))
        }
    }

    /// The second line as `subtitle` has it, given way whole: in two lines, else left out.
    @ViewBuilder
    private var wholeSubtitle: some View {
        switch row {
        case let .song(song):
            WholeCredit(song.display.artists, font: .subheadline)
                .foregroundStyle(.ink2)
        case let .catalog(candidate):
            WholeCredit(candidate.artist, font: .subheadline)
                .foregroundStyle(.ink2)
        case let .playing(pick):
            Label {
                WholeCredit(String(localized: .jotNowPlaying(pick.song.display.artists)), font: .subheadline)
            } icon: {
                Image(systemName: "waveform")
                    .symbolEffect(.variableColor.iterative, options: .repeating)
            }
            .font(.subheadline)
            .foregroundStyle(.goldText)
        case let .typed(_, artist):
            WholeCredit(
                candidates: artist.isEmpty
                    ? [String(localized: .jotTypedSubtitle)]
                    : [String(localized: .jotTypedSubtitleBy(artist)), String(localized: .jotTypedSubtitle)],
                font: .subheadline
            )
            .foregroundStyle(.ink2)
        case .idea:
            WholeCredit(String(localized: .jotIdeaSubtitle), font: .subheadline)
                .foregroundStyle(.ink2)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        switch row {
        case let .song(song):
            SongRowFacts(song: song)
        case .catalog:
            Text(.jotAppleMusic)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.ink2)
        case let .playing(pick):
            KeyBadge(pick.song.effectiveKey, size: .small, songID: pick.song.id)
        case .typed, .idea:
            EmptyView()
        }
    }
}

/// A field's star (docs/design/rows.md, 6; Booth's star column): the picked song's, filled in its key colour
/// (`ink3` with no key yet); while the field is empty, a hollow ring in `ink2`, gold while the field has the
/// focus or listens. 9pt at the default size, a 1.5pt ring (2pt with Increase Contrast). The song line says
/// the same in words, so VoiceOver skips it.
private struct JotStar: View {
    /// The song's key colour; nil while the field is empty.
    let color: Color?
    let isActive: Bool
    let size: CGFloat

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Group {
            if let color {
                Circle().fill(color)
            } else {
                Circle().strokeBorder(isActive ? Color.goldText : Color.ink2, lineWidth: contrast == .increased ? 2 : 1.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Mashup as a word with its glyph (docs/design/rows.md, 6): `ink1` and the filled glyph when on, `ink2`
/// and the outline when off, with no capsule. Its 44pt target comes from padding.
private struct JotWordToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            configuration.label
                .font(.subheadline.weight(.semibold))
                .labelStyle(JotWordLabelStyle())
                .symbolVariant(configuration.isOn ? .fill : .none)
                .foregroundStyle(configuration.isOn ? Color.ink1 : Color.ink2)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(configuration.isOn ? [.isToggle, .isSelected] : .isToggle)
    }
}

private struct JotWordLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon
            configuration.title
        }
    }
}

/// Into's key for this hop, as the fork and the code beside Mashup (`⑂ 12B`, docs/design/rows.md, 6): its
/// own key until another is picked ("in Gflat" picks one too), `ink2`, and `ink1` once it's another. No
/// capsule. The same 24 keys as the transition editor's.
private struct JotKeyMenu: View {
    let song: Song
    @Binding var key: MusicalKey?

    private var played: MusicalKey? { key ?? song.effectiveKey }
    private var isShifted: Bool { key != nil && key != song.effectiveKey }

    var body: some View {
        let shownKey = played.map(KeyName.code)
        let keyText = shownKey.map { Text(verbatim: $0) } ?? Text(.statKey)
        Menu {
            Button { key = nil } label: { Text(.transitionKeyOwn(song.effectiveKey.map(KeyName.code) ?? String(localized: .transitionFactUnknown))) }
            Divider()
            ForEach(CamelotKey.all, id: \.self) { camelot in
                let musical = Camelot.fromCamelot(camelot)
                Button { key = musical == song.effectiveKey ? nil : musical } label: {
                    Text(verbatim: camelot.code + "  " + KeyName.long(musical))
                }
                // "2B, F sharp major": VoiceOver read the menu's "2B  F♯ major" as drawn.
                .accessibilityLabel(Text(verbatim: KeyName.accessibilityLabel(musical)))
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "tuningfork")
                // No key yet: the fork and the word, never a "?" (docs/design/usability-1.md, 2). The fork
                // alone said nothing to someone new (the 2026-11-24 walk).
                // KeyBadge's face: SF Pro with monospaced digits, not SF Mono.
                let font = Font.subheadline.weight(.semibold)
                keyText.font(shownKey == nil ? font : font.monospacedDigit())
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isShifted ? Color.ink1 : Color.ink2)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(.jotKeyLabel))
        .accessibilityInputLabels([keyText, Text(.jotKeyLabel)])
        // "2B, F sharp major": sharps and flats as words, as every key VoiceOver reads.
        .accessibilityValue(Text(verbatim: played.map(KeyName.accessibilityLabel) ?? ""))
        .accessibilityIdentifier("jot.key")
    }
}

#if os(iOS)
/// Jot's fields over its results on iPhone and iPad (docs/design/art-gaps.md, "Jot keeps what you type and what it
/// finds in view"). Its subviews, in order: the fields, the hairline, the results, and the kept field's label and
/// line, measured and never drawn (`JotSheet.keptFieldProbe`). Where the fields scroll (accessibility sizes), the
/// height under the hairline's is claimed in this order:
/// 1. the kept field's block (its label, line and footnote), measured from the copy;
/// 2. the results' `floor` (zero with no results), which gives way only to the first claim;
/// 3. the rest of the fields, but only whole: where all of them fit beside the floor they're as tall as they are,
///    and where they don't, the fields' window is the kept block alone and the results take the rest (the gate,
///    2026-12-03). With no block kept or no results, the fields take what they need of the whole room.
/// Where they don't, they're as tall as they are, as the stack before this had them. The results take what the
/// fields leave. Sized in the layout pass, so a change of text size never meets a stale height.
private struct FieldsOverResults: Layout {
    /// Whether the fields scroll.
    var scrolls: Bool
    var floor: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 4 else { return proposal.replacingUnspecifiedDimensions() }
        let width = proposal.width ?? subviews[0].sizeThatFits(.unspecified).width
        if let height = proposal.height { return CGSize(width: width, height: height) }
        let measure = ProposedViewSize(width: width, height: nil)
        let fields = subviews[0].sizeThatFits(measure).height
        return CGSize(width: width, height: fields + subviews[1].sizeThatFits(measure).height + floor)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 4 else { return }
        let measure = ProposedViewSize(width: bounds.width, height: nil)
        let hairline = subviews[1].sizeThatFits(measure).height
        // A scroll whose top meets the safe area's edge runs on under the title bar, and what's scrolled above its
        // window showed through the bar's glass (the gate, 2026-12-03). Half a point off the edge, it ends at its own
        // top. A clip on it did the same, but then the audit's larger sizes predicted clippings it couldn't name in
        // ListenTests' refused and no-match frames on the phone.
        let inset: CGFloat = scrolls ? 0.5 : 0
        let room = max(bounds.height - hairline - inset, 0)
        let content = subviews[0].sizeThatFits(measure).height
        // A point more, then up to the whole point: the copy came out up to half a point short of the field it copies
        // (the sideways iPad at AX3), and what's under the block starts with blank room (the connector's row, the
        // details' padding), so the point shows nothing of it.
        let kept = subviews[3].sizeThatFits(measure).height
        let window = kept > 0 ? (kept + 1).rounded(.up) : 0
        let fields = if !scrolls {
            content
        } else if kept > 0, floor > 0, content > room - floor {
            min(window, content, room)
        } else {
            min(content, room)
        }
        let width = bounds.width
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + inset), anchor: .topLeading,
                          proposal: ProposedViewSize(width: width, height: fields))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + inset + fields), anchor: .topLeading,
                          proposal: ProposedViewSize(width: width, height: hairline))
        subviews[2].place(at: CGPoint(x: bounds.minX, y: bounds.minY + inset + fields + hairline), anchor: .topLeading,
                          proposal: ProposedViewSize(width: width, height: max(room - fields, 0)))
        subviews[3].place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: width, height: kept))
    }
}
#endif

// MARK: - Listen's matched footnote

/// "Matched by Shazam" with the Apple Music link, under a field holding a heard song. One line with the link at
/// the trailing edge; at accessibility sizes the link goes on the line under the words, leading. Its own view so
/// only the footnote reads the Dynamic Type size, not the whole sheet.
private struct ListenMatchedFootnote: View {
    /// "from" or "into", for its identifiers; nil in the measured copy, which has none.
    let side: String?
    let appleMusicURL: URL?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) {
                    mark.padding(.top, 6)
                    link
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    mark
                    Spacer(minLength: 8)
                    link
                }
            }
        }
        .frame(minHeight: 28)
        .font(.footnote)
        .foregroundStyle(.ink2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var mark: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "shazam.logo")
                .accessibilityHidden(true)
            Text(.listenMatched)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
                .accessibilityIdentifier(side.map { "jot.listen.matched.\($0)" } ?? "")
        }
    }

    /// "Apple Music ↗": the song in Apple Music, required for every match there (DPLA 3.3.6(E)). The words and
    /// the arrow stay together on one line at every size; the 44pt target comes from padding.
    @ViewBuilder
    private var link: some View {
        if let appleMusicURL {
            Link(destination: appleMusicURL) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(.listenAppleMusic)
                        .lineLimit(1)
                    Image(systemName: "arrow.up.forward")
                        .imageScale(.small)
                        .accessibilityHidden(true)
                }
                .fixedSize()
                .padding(.vertical, 13)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier(side.map { "jot.listen.appleMusic.\($0)" } ?? "")
        }
    }
}
