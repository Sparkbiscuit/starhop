import StarhopCore
import SwiftUI

/// Share a set as a Star Map image, a text set sheet, CSV, an M3U8 playlist or rekordbox XML, through the
/// system share sheet. The image is free and comes first. The words of the file formats are StarhopCore's.
///
/// On iPhone and iPad it also saves the set as a playlist in the person's Apple Music library (M1 step 2,
/// `AppleMusicPlaylistExport`), when the page passes `onSaveToAppleMusic` and the set has a song from the
/// catalog. The Mac leaves that out: MusicKit can't make library playlists there
/// (docs/research/platform-facts.md, 5), and a button that can't work isn't shown.
///
/// The four file exports are Starhop Pro: on the free plan each stays in the menu and opens the plans sheet.
/// The Apple Music playlist is always free (App Review 4.5.2), and so is Back Up Library (`BackupShareLink`).
struct SetShareMenu: View {
    let setlist: Setlist
    let hasStarMap: Bool
    let starMap: ShareCardImage?
    /// Saves the set as an Apple Music playlist; nil leaves the item out.
    var onSaveToAppleMusic: ((ExportedSet) -> Void)?

    @Environment(LibraryModel.self) private var library
    @Environment(AppleMusic.self) private var appleMusic
    @Environment(\.proGate) private var proGate

    private var exported: ExportedSet {
        ExportedSet(
            setlist: setlist, songs: library.songs, transitions: library.transitions,
            untitledName: String(localized: setlist.kind == .chain ? .chainDefaultName : .setDefaultName)
        )
    }

    var body: some View {
        let set = exported
        Menu {
            if hasStarMap {
                starMapItem
                Divider()
            }
            export(SetSheetFile(set: set, link: starMap?.link, shared: shared(set)), .shareSetSheet, "doc.plaintext")
            export(SetCSVFile(set: set), .shareCsv, "tablecells")
            export(SetM3U8File(set: set), .sharePlaylist, "music.note.list")
            export(RekordboxXMLFile(set: set), .shareRekordbox, "chevron.left.forwardslash.chevron.right")
            if let onSaveToAppleMusic, appleMusic.canSavePlaylists, !AppleMusicPlaylistExport.catalogIDs(of: set).isEmpty {
                Divider()
                Button {
                    onSaveToAppleMusic(set)
                } label: {
                    Label { Text(.shareAppleMusic) } icon: { Image(systemName: "music.note") }
                }
                .accessibilityIdentifier("set.share.appleMusic")
            }
        } label: {
            Label { Text(.shareSet) } icon: { Image(systemName: "square.and.arrow.up") }
        }
        .menuOrder(hasStarMap ? .fixed : .automatic)
        .accessibilityIdentifier("set.share")
    }

    /// The set as its share link carries it (docs/design/share-links.md), for the set sheet's last line until the
    /// card is drawn. Nil for a set with no songs.
    private func shared(_ set: ExportedSet) -> SharedSelection? {
        let songs = setlist.items.compactMap { library.song($0.songID) }
        guard !songs.isEmpty else { return nil }
        // A chain goes as a path, under its own name.
        return ShareMessage.selection(
            kind: setlist.kind == .chain ? .path : .set, name: set.name, songIDs: songs.map(\.id),
            songs: songs.map { $0.shared() }, in: library
        )
    }

    private var starMapItem: some View {
        Group {
            if let starMap {
                ShareLink(item: starMap, message: starMap.message, preview: starMap.preview) {
                    starMapLabel
                }
            } else {
                Button {} label: { starMapLabel }
                    .disabled(true)
            }
        }
        .accessibilityIdentifier("set.share.starMap")
    }

    private var starMapLabel: some View {
        Label { Text(.shareStarMap) } icon: { Image(systemName: "photo") }
    }

    /// A file export: the share sheet on Pro; on the free plan the same item, opening the plans sheet.
    @ViewBuilder
    private func export(_ item: some Transferable, _ title: LocalizedStringResource, _ glyph: String) -> some View {
        if proGate.isPro {
            ShareLink(item: item, preview: SharePreview(Text(title))) {
                Label { Text(title) } icon: { Image(systemName: glyph) }
            }
        } else {
            Button {
                proGate.present(.export)
            } label: {
                Label { Text(title) } icon: { Image(systemName: glyph) }
            }
        }
    }
}

/// Saves a set as a playlist in the person's Apple Music library and says how it went, in an alert: saved
/// (leaving out the songs the catalog doesn't have), or why not (Apple Music not allowed, Sync Library off,
/// or Apple Music refused or didn't answer in 30 seconds). Each save makes a new playlist named for the set.
/// iPhone and iPad; on the Mac it does nothing, and the menu never asks it to.
struct AppleMusicPlaylistExport: ViewModifier {
    /// The set to save; set by the Share menu, cleared once it's done.
    @Binding var request: ExportedSet?

    @Environment(AppleMusic.self) private var appleMusic
    @State private var outcome: Outcome?

    enum Outcome: Hashable {
        /// Saved as `name`; `songs` is the set's length, `leftOut` whether the catalog lacked some of them.
        case saved(name: String, songs: Int, leftOut: Bool)
        case failed(AppleMusic.PlaylistSaveFailure)
    }

    /// The set's songs on Apple Music, by catalog ID, in running order.
    static func catalogIDs(of set: ExportedSet) -> [String] {
        set.rows.compactMap { row in
            row.song.appleMusicId.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        }
    }

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .task(id: request) {
                guard let set = request else { return }
                outcome = await save(set)
                request = nil
            }
            // A set of eight or more saved is a moment for the rating prompt, once its alert has gone, so the
            // system's rating sheet never comes up over it (ReviewPrompt, 1.1.1).
            .onChange(of: outcome) { old, new in
                if new == nil, case let .saved(_, songs, _)? = old { ReviewPrompt.shared.setSaved(songs: songs) }
            }
            .alert(
                Text(outcome.map(Self.title) ?? .playlistExportDoneTitle),
                isPresented: Binding(get: { outcome != nil }, set: { if !$0 { outcome = nil } }),
                presenting: outcome
            ) { _ in
                Button {
                    outcome = nil
                } label: {
                    Text(.actionOk)
                }
            } message: { outcome in
                Text(Self.message(outcome))
            }
        #else
        content
        #endif
    }

    #if os(iOS)
    private func save(_ set: ExportedSet) async -> Outcome {
        let ids = Self.catalogIDs(of: set)
        let music = appleMusic
        let description = String(localized: .playlistExportDescription)
        let result = await Deadline.value(within: .seconds(30)) {
            await music.savePlaylist(name: set.name, description: description, catalogIDs: ids)
        }
        switch result {
        case let .success(count)?:
            return .saved(name: set.name, songs: set.rows.count, leftOut: count < set.rows.count)
        case let .failure(reason)?:
            return .failed(reason)
        case nil:
            return .failed(.failed)
        }
    }
    #endif

    private static func title(_ outcome: Outcome) -> LocalizedStringResource {
        switch outcome {
        case .saved: .playlistExportDoneTitle
        case .failed: .playlistExportFailedTitle
        }
    }

    private static func message(_ outcome: Outcome) -> LocalizedStringResource {
        switch outcome {
        case let .saved(name, _, leftOut): leftOut ? .playlistExportDoneMessageSome(name) : .playlistExportDoneMessage(name)
        case .failed(.needsAccess): .playlistExportFailedAccess
        case .failed(.librarySyncOff): .playlistExportFailedSync
        case .failed(.failed): .playlistExportFailedMessage
        }
    }
}

/// Back Up Library: the whole library as a .starhop.json file, through the share sheet (Files, AirDrop,
/// Mail). The only way to keep a copy until iCloud sync arrives.
struct BackupShareLink: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        if let database = library.database {
            ShareLink(
                item: LibraryBackupFile(database: database, nameStem: String(localized: .backupNameStem)),
                preview: SharePreview(Text(.shareBackup))
            ) {
                Label { Text(.shareBackup) } icon: { Image(systemName: "externaldrive") }
            }
            .accessibilityIdentifier("library.backup")
        }
    }
}
