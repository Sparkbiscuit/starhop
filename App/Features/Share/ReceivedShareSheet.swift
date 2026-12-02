import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The shared sheet (docs/design/share-links.md, In the app): a set or path someone sent as a link, over
/// wherever the window is. It never moves the Star Map, the Library or a set until Add.
///
/// - **The toolbar:** Cancel at the leading edge; Add at the trailing edge, the sheet's one gold word, off until
///   the songs are matched. On the Mac, Cancel and Add sit at the foot (Escape and Return).
/// - **The sky** (`SharedSky`), 220 pt tall (240 on iPad and the Mac), full width.
/// - **The title**, 24 pt bold, two lines at most, a path broken before its destination as the card does; the
///   card's summary; and one line on what Add does.
/// - **The rows**, as Paste Notes' review draws them: the artwork (its play button the only thing to tap), the
///   title, the artist, the key and BPM, and under the artist In your library or Not in Apple Music.
/// - **A broken link** or **one from a newer Starhop** shows only the night and two lines, with Cancel.
struct ReceivedShareSheet: View {
    let share: AppModel.ReceivedShare
    let onDone: () -> Void

    var body: some View {
        switch share.reading {
        case let .selection(selection):
            SharedSelectionSheet(selection: selection, onDone: onDone)
        case .newer:
            SharedProblemSheet(title: .sharedNewerTitle, line: .importErrorNewerMessage, onDone: onDone)
        case .broken:
            SharedProblemSheet(title: .sharedBrokenTitle, line: .sharedBrokenLine, onDone: onDone)
        }
    }
}

// MARK: - A set or path

private struct SharedSelectionSheet: View {
    let selection: SharedSelection
    let onDone: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(AppleMusic.self) private var music
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(\.proGate) private var proGate
    @State private var model: ReceivedShareModel
    /// Matching has taken over 300 ms, so the sheet says so.
    @State private var showsMatching = false
    @State private var addFailed = false
    @State private var width: CGFloat = 0
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 24

    init(selection: SharedSelection, onDone: @escaping () -> Void) {
        self.selection = selection
        self.onDone = onDone
        _model = State(initialValue: ReceivedShareModel(selection: selection))
    }

    /// 240 pt on iPad and the Mac (a 540 pt form sheet), 220 pt on iPhone.
    private var skyHeight: CGFloat { width > 500 ? 240 : 220 }

    var body: some View {
        Group {
            #if os(iOS)
            NavigationStack {
                page
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .cancel) { onDone() }
                                .accessibilityIdentifier("shared.cancel")
                        }
                        ToolbarItem(placement: .primaryAction) {
                            Button(action: add) {
                                Text(.sharedAdd)
                                    .fontWeight(.semibold)
                            }
                            .disabled(!canAdd)
                            .keyboardShortcut(.return, modifiers: .command)
                            .accessibilityIdentifier("shared.add")
                        }
                    }
                    .navigationBarTitleDisplayMode(.inline)
            }
            #else
            VStack(spacing: 0) {
                page
                Divider()
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button { onDone() } label: {
                        Text(.actionCancel)
                            .foregroundStyle(Color.ink1)
                    }
                    .buttonStyle(.glass)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("shared.cancel")
                    NotesGoldButton(title: .sharedAdd, action: add)
                        .disabled(!canAdd)
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("shared.add")
                }
                .controlSize(.large)
                .padding(12)
            }
            .frame(width: 540, height: 680)
            #endif
        }
        .background(Color.nightNavy)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // Matching waits for the library's first read (a link can arrive with the launch). Add counts what's
        // saved as the library is then, and lands each song on the one that's live then.
        .task(id: library.phase == .ready) {
            guard library.phase == .ready else { return }
            await model.match(music: music, librarySongs: library.songs)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            showsMatching = true
        }
        #if DEBUG
        // `-StarhopOpenShareAdd YES`: Add, tapped once the songs have matched, a moment after the sheet is up so
        // a plans sheet can come up over it.
        .task(id: canAdd) {
            guard canAdd, SharedLinkDebug.wantsAddTap else { return }
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled, canAdd, SharedLinkDebug.takeAddTap() else { return }
            add()
        }
        #endif
    }

    // MARK: - The page

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SharedSky(selection: selection, height: skyHeight)
                VStack(alignment: .leading, spacing: 0) {
                    title
                    Text(details.words)
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                        .padding(.top, 6)
                    addsLine
                        .font(.subheadline)
                        .foregroundStyle(Color.ink2)
                        .padding(.top, 12)
                        .accessibilityIdentifier("shared.adds")
                    if addFailed {
                        Text(.sharedFailed)
                            .font(.footnote)
                            .foregroundStyle(Color.ink2)
                            .padding(.top, 6)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
                LazyVStack(spacing: 0) {
                    ForEach(selection.songs.indices, id: \.self) { index in
                        Divider()
                            .overlay(Color.hairline)
                            .padding(.leading, 20)
                        SharedSongRow(
                            song: selection.songs[index], display: model.display[index], match: model.matches[index], index: index
                        )
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.nightNavy)
    }

    /// The shared name, 24 pt bold, two lines at most. A path breaks before its destination, as the card does,
    /// when the whole name doesn't fit one line.
    private var title: some View {
        let name = selection.name
        let font = Font.system(size: titleSize, weight: .bold)
        return ViewThatFits(in: .horizontal) {
            Text(verbatim: name)
                .lineLimit(1)
            if let lines = pathLines {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: lines.head).lineLimit(1)
                    Text(verbatim: lines.destination).lineLimit(1)
                }
            }
            Text(verbatim: name)
                .lineLimit(2)
        }
        .font(font)
        .foregroundStyle(Color.ink1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("shared.title")
    }

    /// A path's name in two halves, "Lemonade Lido to" and "Last Tram Home", when it ends with its last song.
    private var pathLines: (head: String, destination: String)? {
        guard selection.kind == .path, let last = model.display.last?.title, selection.name.hasSuffix(last) else { return nil }
        let head = String(selection.name.dropLast(last.count)).trimmingCharacters(in: .whitespaces)
        return head.isEmpty ? nil : (head, last)
    }

    private var details: ShareCardDetails {
        ShareCardDetails(isPath: selection.kind == .path, tempos: selection.songs.map(\.bpm), more: selection.more)
    }

    /// What Add does: "Adds 3 new songs and 11 transitions as ideas.", or that every song's here already, or
    /// that Free has no room for the set; "Matching 3 of 12" while matching takes more than 300 ms.
    @ViewBuilder
    private var addsLine: some View {
        if model.isMatching {
            if showsMatching {
                Text(.pasteNotesMatching(model.matchedCount, model.total))
            } else {
                Text(verbatim: " ")
            }
        } else if let plan = model.plan(library: library) {
            if needsSetRoom {
                Text(.sharedOverLimit)
            } else if plan.newSongs == 0 {
                Text(.sharedAllHere)
            } else {
                Text(.sharedAdds(songs: plan.newSongs, transitions: plan.newTransitions))
            }
        }
    }

    // MARK: - Adding

    private var canAdd: Bool {
        !model.isMatching && library.phase == .ready
    }

    /// A set, on the free plan with its one set taken.
    private var needsSetRoom: Bool {
        selection.kind == .set && !proGate.allowance.allows(.newSet)
    }

    /// Add: on the free plan over its limits, the plans sheet first, with its headline for the set or the
    /// transitions. Pro adds it all; its Continue Free adds the songs and the transitions that fit, and no set.
    /// Closing it any other way (a swipe, the close, Escape) adds nothing and leaves this sheet up.
    private func add() {
        guard canAdd, let plan = model.plan(library: library) else { return }
        let allowance = proGate.allowance
        let needsTransitionRoom = !allowance.allows(.newTransitions(plan.newTransitions))
        guard needsSetRoom || needsTransitionRoom else {
            commit(plan, withinFree: false)
            return
        }
        proGate.present(needsSetRoom ? .setLimit : .transitionLimit) {
            commit(plan, withinFree: false)
        } onFree: {
            commit(plan, withinFree: true)
        }
    }

    private func commit(_ plan: ReceivedShareModel.Plan, withinFree: Bool) {
        let allowance = proGate.allowance
        let makesSet = selection.kind == .set && (!withinFree || allowance.allows(.newSet))
        guard let written = actions.addShared(
            plan, links: selection.links, setName: makesSet ? selection.name : nil,
            transitionLimit: withinFree ? allowance.transitionsLeft : nil
        ) else {
            addFailed = true
            return
        }
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
        onDone()
        if let first = written.songIDs.compactMap({ $0 }).first {
            app.showOnMap(first, once: library)
        }
    }
}

// MARK: - A row

/// One shared song, as Paste Notes' review draws a line: the artwork (with its preview to play, when there is
/// one), the title and artist, the key and BPM, and under the artist what the song is to this library.
private struct SharedSongRow: View {
    let song: SharedSelection.Song
    let display: DisplayTitle.Parts
    let match: ReceivedShareModel.Match?
    let index: Int

    var body: some View {
        HStack(spacing: 12) {
            artwork
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: display.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ink1)
                        .lineLimit(1)
                    if !display.artists.isEmpty {
                        Text(verbatim: display.artists)
                            .font(.subheadline)
                            .foregroundStyle(Color.ink2)
                            .lineLimit(1)
                    }
                    state
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                SongRowFacts(key: song.musicalKey, bpm: song.bpm)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("shared.row.\(index)")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(minHeight: 64)
    }

    @ViewBuilder
    private var artwork: some View {
        switch match {
        case let .inLibrary(found)?:
            PreviewButton(song: found, style: .artwork, artSize: 44, isListRow: true)
        case let .new(candidate)?:
            PreviewButton(song: Song(candidate: candidate), style: .artwork, artSize: 44, isListRow: true)
        case .notInCatalog?, nil:
            ArtworkView(template: nil, size: 44, key: song.musicalKey, showsCode: false)
                .accessibilityHidden(true)
        }
    }

    /// In your library, with its tick; Not in Apple Music; nothing for a song that comes in new.
    @ViewBuilder
    private var state: some View {
        switch match {
        case .inLibrary?:
            HStack(spacing: 4) {
                // The words say it: the tick read as the row's being selected ("Selected, Low Tide…").
                Image(systemName: "checkmark")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
                Text(.sharedInLibrary)
            }
            .font(.footnote)
            .foregroundStyle(Color.ink2)
        case .notInCatalog?:
            Text(.sharedNotInCatalog)
                .font(.footnote)
                .foregroundStyle(Color.ink2)
        case .new?, nil:
            EmptyView()
        }
    }
}

// MARK: - A link that doesn't open

/// A broken link, or one from a newer Starhop: only the night, a 22 pt bold title and a line, with Cancel.
private struct SharedProblemSheet: View {
    let title: LocalizedStringResource
    let line: LocalizedStringResource
    let onDone: () -> Void

    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 22

    var body: some View {
        Group {
            #if os(iOS)
            NavigationStack {
                words
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .cancel) { onDone() }
                                .accessibilityIdentifier("shared.cancel")
                        }
                    }
                    .navigationBarTitleDisplayMode(.inline)
            }
            #else
            VStack(spacing: 0) {
                words
                Divider()
                HStack {
                    Spacer(minLength: 0)
                    Button { onDone() } label: {
                        Text(.actionCancel)
                            .foregroundStyle(Color.ink1)
                    }
                    .buttonStyle(.glass)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("shared.cancel")
                }
                .controlSize(.large)
                .padding(12)
            }
            .frame(width: 540, height: 360)
            #endif
        }
        .background(Color.nightNavy)
    }

    private var words: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(Color.ink1)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("shared.problem")
            Text(line)
                .font(.subheadline)
                .foregroundStyle(Color.ink2)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nightNavy)
    }
}

// MARK: - Presenting

extension View {
    /// Presents the shared sheet for `share`: a large sheet on iPhone, a form sheet on iPad, and a 540 pt sheet
    /// on the Mac, always on the night.
    func receivedShareSheet(_ share: Binding<AppModel.ReceivedShare?>) -> some View {
        sheet(item: share) { received in
            ReceivedShareSheet(share: received) { share.wrappedValue = nil }
                .preferredColorScheme(.dark)
                .presentsPlans()
                #if os(iOS)
                .tint(.goldText)
                .presentationDetents([.large])
                .presentationSizing(.form)
                #endif
        }
    }
}

extension AppModel {
    /// Show in Star Map for a song just written, once the library has it (its observation lands a moment after
    /// the write), or after a second whatever.
    func showOnMap(_ id: String, once library: LibraryModel) {
        Task { @MainActor [weak self] in
            for _ in 0..<20 where library.song(id) == nil {
                try? await Task.sleep(for: .milliseconds(50))
            }
            self?.showOnMap(id)
        }
    }
}
