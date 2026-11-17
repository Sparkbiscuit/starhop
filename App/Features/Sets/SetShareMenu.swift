import StarhopCore
import SwiftUI

/// Share a set (docs/milestones.md, M1 step 10): the set sheet as text, CSV, an M3U8 playlist, or rekordbox
/// XML, each through the system's share sheet. The words of each format are StarhopCore's (Exports).
struct SetShareMenu: View {
    let setlist: Setlist

    @Environment(LibraryModel.self) private var library

    private var exported: ExportedSet {
        ExportedSet(
            setlist: setlist, songs: library.songs, transitions: library.transitions,
            untitledName: String(localized: setlist.kind == .chain ? .chainDefaultName : .setDefaultName)
        )
    }

    var body: some View {
        let set = exported
        Menu {
            ShareLink(item: SetSheetFile(set: set), preview: SharePreview(Text(.shareSetSheet))) {
                Label { Text(.shareSetSheet) } icon: { Image(systemName: "doc.plaintext") }
            }
            ShareLink(item: SetCSVFile(set: set), preview: SharePreview(Text(.shareCsv))) {
                Label { Text(.shareCsv) } icon: { Image(systemName: "tablecells") }
            }
            ShareLink(item: SetM3U8File(set: set), preview: SharePreview(Text(.sharePlaylist))) {
                Label { Text(.sharePlaylist) } icon: { Image(systemName: "music.note.list") }
            }
            ShareLink(item: RekordboxXMLFile(set: set), preview: SharePreview(Text(.shareRekordbox))) {
                Label { Text(.shareRekordbox) } icon: { Image(systemName: "chevron.left.forwardslash.chevron.right") }
            }
        } label: {
            Label { Text(.shareSet) } icon: { Image(systemName: "square.and.arrow.up") }
        }
        .accessibilityIdentifier("set.share")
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
