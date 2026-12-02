import StarhopCore
import SwiftUI

/// One song in a set, with the song after it: what one list row of the set page holds.
struct SetEntry: Identifiable {
    let item: SetItem
    let song: Song
    /// Where it sits among the songs shown, from 1.
    let position: Int
    /// The song after it, which the line under it joins it to; nil for the last.
    let next: Song?
    /// The saved transition from this song into the next, or a mashup between them; nil when the pair isn't
    /// saved, and for the last song.
    let saved: StarhopCore.Transition?

    var id: String { item.itemID }
}

/// One list row of a set page (docs/design/m1-screens.md, "The set page"): the song's line, then, except for
/// the last song, the line between it and the next. One row, so `.onMove` moves a song with its line and the
/// line recomputes after the drop. In edit mode the between line folds away, so the reorder handles sit
/// along the songs.
struct SetEntryRow: View {
    let entry: SetEntry
    let setlist: Setlist
    /// Every set and chain, for the song's Add to Set menu.
    let setlists: [Setlist]
    let isFirst: Bool
    let isLast: Bool
    let isEditing: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            SetSongRow(entry: entry, setlist: setlist, setlists: setlists, isFirst: isFirst, isLast: isLast, isEditing: isEditing)
            if let next = entry.next {
                SetTransitionRow(
                    itemID: entry.id, from: entry.song, to: next, saved: entry.saved,
                    slope: MixCheck.setSlope(at: entry.position - 1, count: setlist.items.count, energyShape: setlist.energyShape)
                )
                    // Folded to nothing in Edit mode, width too: its text has a minimum width of its own, and a
                    // row is as wide as its widest part, so a pair with a long line made its song's row wider
                    // than the room the delete and reorder controls leave, and the BPM met the reorder handle
                    // (the art director's second phone pass, 2026-11-24). The last song has no line, and fit.
                    .frame(maxWidth: isEditing ? 0 : nil, maxHeight: isEditing ? 0 : nil, alignment: .topLeading)
                    .clipped()
                    .opacity(isEditing ? 0 : 1)
                    .allowsHitTesting(!isEditing)
                    // Only while editing: an outer `accessibilityHidden(false)` undid the line's own hiding of its
                    // drawn parts, which VoiceOver then read after the line's button (the 1.1 walk).
                    .accessibilityHidden(true, isEnabled: isEditing)
            }
        }
        .animation(Motion.standard.animation(reduceMotion: reduceMotion), value: isEditing)
    }
}

/// A song's line on a set page (docs/design/rows.md, 2), on the night with no background, rail or divider:
/// its position ("01", 13pt monospaced digits in `ink2`, in a 20pt column at the leading margin), its art
/// (one tap plays the preview), the title (17 semibold) over the artists (14, `ink2`), and its key's code
/// and BPM in fixed trailing columns. A tap opens the song: pushed on iPhone, the inspector on iPad and the
/// Mac, where the row also stays selected (in `surface3` on iPad) so the Set menu's Move and Remove, and ⌫,
/// act on it. 60pt tall, 44 on the Mac.
///
/// At accessibility sizes the key and BPM drop under the artists, as `SongRow` does. VoiceOver reads
/// "1. Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM." with actions to show it on the map, move it
/// and take it out.
struct SetSongRow: View {
    let entry: SetEntry
    let setlist: Setlist
    let setlists: [Setlist]
    let isFirst: Bool
    let isLast: Bool
    /// Edit mode: on iPhone the "01" steps aside so the key and BPM keep their columns beside the
    /// delete and reorder controls (the M1 gate), as iPad's edit mode already has room for.
    var isEditing = false

    @Environment(AppModel.self) private var app
    @Environment(LibraryActions.self) private var actions
    @Environment(PreviewPlayer.self) private var player
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var positionWidth: CGFloat = SetLayout.positionWidth
    /// The artists' size: 14pt at the default text size.
    @ScaledMetric(relativeTo: .subheadline) private var artistSize: CGFloat = 14
    /// The least room the names need before the columns give way to the stacked layout.
    @ScaledMetric(relativeTo: .body) private var namesMinimum: CGFloat = 120

    private var song: Song { entry.song }

    private var hidesPosition: Bool {
        #if os(iOS)
        isEditing && app.isCompact
        #else
        false
        #endif
    }

    private var isSelected: Bool {
        !app.isCompact && app.selectedSetItemID == entry.id
    }

    var body: some View {
        HStack(alignment: dynamicTypeSize.isAccessibilitySize ? .top : .center, spacing: SetLayout.positionGap) {
            if !hidesPosition {
                position
            }
            HStack(alignment: dynamicTypeSize.isAccessibilitySize ? .top : .center, spacing: SetLayout.artGap) {
                PreviewButton(song: song, style: .artwork, artSize: SetLayout.songArt, isListRow: true)
                songButton
            }
        }
        .frame(minHeight: SetLayout.songLine)
        .background {
            // The selected song on iPad: `surface3` behind the line, never the system's tint. Not on the
            // Mac, where the list's own selection is the one gold fill behind the whole row (this fill
            // covered the song's lines and left gold only under the relation line).
            #if os(iOS)
            if isSelected {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.surface3)
                    .padding(.horizontal, -8)
                    .padding(.vertical, 2)
                    .transition(.opacity)
            }
            #endif
        }
        .animation(Motion.standard, value: isSelected)
        .contextMenu {
            SetSongMenuItems(
                entry: entry, setlist: setlist, setlists: setlists, isFirst: isFirst, isLast: isLast,
                app: app, actions: actions, player: player, onAdded: { Haptics.lightImpact() }
            )
        }
    }

    /// "01": where the song sits in the set, in the leading column the rail once had. Read in the row's own
    /// label ("1. Wasted…"), so VoiceOver skips it here.
    private var position: some View {
        Text(verbatim: entry.position.formatted(.number.precision(.integerLength(2...))))
            .font(.footnote.monospacedDigit())
            .modifier(SetPositionStyle())
            .lineLimit(1)
            .frame(width: positionWidth, alignment: .leading)
            .accessibilityHidden(true)
            .transition(.opacity)
    }

    // MARK: - The tappable part

    /// Title, artists, key and BPM: everything but the art.
    @ViewBuilder
    private var songButton: some View {
        #if os(iOS)
        Button(action: open) {
            songContent
                .foregroundStyle(Color.primary)
        }
        .modifier(SetSongAccessibility(entry: entry, label: spokenLabel, isFirst: isFirst, isLast: isLast, setlist: setlist))
        // One element in place of the button's children drops its trait and its press: VoiceOver read the song
        // with no "button" (the 1.1 walk). Both back, as Booth's options have them.
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("set.row.\(entry.id)")
        #else
        // On the Mac the list's own selection does the selecting (a click, the arrows); the tap also opens
        // the song, even where the row was already selected and the inspector shows something else.
        songContent
            .contentShape(Rectangle())
            .simultaneousGesture(TapGesture().onEnded(open))
            .accessibilityAddTraits(.isButton)
            .modifier(SetSongAccessibility(entry: entry, label: spokenLabel, isFirst: isFirst, isLast: isLast, setlist: setlist))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("set.row.\(entry.id)")
        #endif
    }

    /// One line each for the title and artists, with the key and BPM in their columns, in every mode;
    /// only accessibility sizes stack them (the M1 gate: in iPhone edit mode a long artist line wrapped and
    /// pushed the key and BPM to a third line).
    @ViewBuilder
    private var songContent: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    columns
                    stacked
                }
            } else {
                columns
            }
        }
        // The line's full height opens the song, not just the two lines of text.
        .frame(maxWidth: .infinity, minHeight: SetLayout.songLine, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func open() {
        if !app.isCompact { app.selectedSetItemID = entry.id }
        app.showSong(song.id)
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: song.display.title)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(verbatim: song.display.artists)
                .font(.system(size: artistSize))
                .setSecondaryText()
                .lineLimit(1)
        }
    }

    /// Names, then the key and BPM columns.
    private var columns: some View {
        HStack(spacing: 8) {
            names
                .frame(minWidth: 0, idealWidth: namesMinimum, maxWidth: .infinity, alignment: .leading)
            SongRowFacts(song: song)
        }
    }

    /// Accessibility sizes: names over the badge and BPM, wrapping instead of truncating.
    private var stacked: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: song.display.title)
                .font(.body.weight(.semibold))
                .foregroundStyle(.primary)
            Text(verbatim: song.display.artists)
                .font(.system(size: artistSize))
                .setSecondaryText()
            // A line of words from the names' edge, not a column (whole-names.md, the gate).
            SongFactsLine(song: song)
                .padding(.top, 2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 6)
    }

    /// "1. Wasted, Tiësto, Matthew Koma. 10B, D major. 112 BPM."
    private var spokenLabel: String {
        let parts = [
            song.display.title + ", " + song.display.artists,
            KeyName.accessibilityLabel(song.effectiveKey),
            BPMText.accessibilityLabel(song.effectiveBPM),
        ]
        let sentences = parts.map { $0.hasSuffix(".") ? $0 : $0 + "." }.joined(separator: " ")
        return String(localized: .setSongSpoken(entry.position, sentences))
    }
}

/// The position's colour: `ink2` (the mock's `ink3` read 4.3:1 in the accessibility audit, art bar rule
/// 15), or the system's secondary on a selected Mac row in the accent colour.
private struct SetPositionStyle: ViewModifier {
    @Environment(\.backgroundProminence) private var prominence

    func body(content: Content) -> some View {
        content.foregroundStyle(prominence == .increased ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.ink2))
    }
}

/// A song line's VoiceOver: one element with its label, and the actions its context menu has.
private struct SetSongAccessibility: ViewModifier {
    let entry: SetEntry
    let label: String
    let isFirst: Bool
    let isLast: Bool
    let setlist: Setlist

    @Environment(AppModel.self) private var app
    @Environment(LibraryActions.self) private var actions

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: label))
            // Voice Control answers to the title the line shows.
            .accessibilityInputLabels([Text(verbatim: entry.song.display.title)])
            .accessibilityAction(named: Text(.commandShowOnMap)) {
                app.showOnMap(entry.song.id)
            }
            .accessibilityAction(named: Text(.commandMoveUp)) {
                if !isFirst { actions.moveSong(itemID: entry.id, inSet: setlist.id, by: -1) }
            }
            .accessibilityAction(named: Text(.commandMoveDown)) {
                if !isLast { actions.moveSong(itemID: entry.id, inSet: setlist.id, by: 1) }
            }
            .accessibilityAction(named: Text(setlist.kind == .chain ? .commandRemoveFromChain : .commandRemoveFromSet)) {
                actions.removeSong(itemID: entry.id, fromSet: setlist.id)
                if app.selectedSetItemID == entry.id { app.selectedSetItemID = nil }
            }
    }
}

/// A song's context menu on a set page: Play Preview, Show Song, Show on Map, Add to Set, Move Up, Move
/// Down and Remove from Set (or Chain), which never asks. The models come in as values, as `SongMenuItems`'
/// do.
struct SetSongMenuItems: View {
    let entry: SetEntry
    let setlist: Setlist
    let setlists: [Setlist]
    let isFirst: Bool
    let isLast: Bool
    let app: AppModel
    let actions: LibraryActions
    let player: PreviewPlayer
    /// A song went into another set: the row's light impact.
    let onAdded: () -> Void

    var body: some View {
        let song = entry.song
        Button {
            player.toggle(song)
        } label: {
            let playing = player.isPlaying(song.id)
            SetLabel(player.toggleLabel(for: song, playing: playing), playing ? "pause.fill" : "play.fill")
        }
        .disabled(!player.canPlay(song))
        Button {
            if !app.isCompact { app.selectedSetItemID = entry.id }
            app.showSong(song.id)
        } label: {
            SetLabel(.mapShowSong, "music.note")
        }
        Button {
            app.showOnMap(song.id)
        } label: {
            SetLabel(.commandShowOnMap, AppSection.map.systemImage)
        }
        StartBoothHereButton(start: .slot(setlist, entry.id))
        Menu {
            Button {
                // A new set, so the free plan's one may be taken (the plans sheet comes up instead).
                guard app.allows(.newSet) else { return }
                actions.newSet(kind: .set, songIDs: [song.id])
                onAdded()
            } label: {
                SetLabel(.commandNewSet, "plus")
            }
            Divider()
            // Newest change first, as the Sets list orders them; this set is where the song is already.
            ForEach(setlists.filter { $0.id != setlist.id }) { other in
                Button {
                    actions.addSongs([song.id], toSet: other.id)
                    onAdded()
                } label: {
                    SetLabel(verbatim: other.name, other.kind.systemImage)
                }
            }
        } label: {
            SetLabel(.commandAddToSet, "text.badge.plus")
        }
        Divider()
        Button {
            actions.moveSong(itemID: entry.id, inSet: setlist.id, by: -1)
        } label: {
            SetLabel(.commandMoveUp, "arrow.up")
        }
        .disabled(isFirst)
        Button {
            actions.moveSong(itemID: entry.id, inSet: setlist.id, by: 1)
        } label: {
            SetLabel(.commandMoveDown, "arrow.down")
        }
        .disabled(isLast)
        Button(role: .destructive) {
            actions.removeSong(itemID: entry.id, fromSet: setlist.id)
            if app.selectedSetItemID == entry.id { app.selectedSetItemID = nil }
        } label: {
            SetLabel(setlist.kind == .chain ? .commandRemoveFromChain : .commandRemoveFromSet, "minus.circle")
        }
    }
}
