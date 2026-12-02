import CoreTransferable
import Foundation
import StarhopCore
import StarhopStore
import UniformTypeIdentifiers

// What a share sheet, a drag or a file exporter is handed for each export (docs/milestones.md, M1 step 10):
// a value that becomes a file when the system asks for it, with the right type and a name made from the set's.
// The text of each format is StarhopCore's (`SetSheet`, `SetCSV`, `SetM3U8`, `RekordboxXML`) and the backup is
// StarhopStore's (`BackupExporter`); these only write it out. No screens and no words: the app passes the
// untitled name, the set sheet's last line and the backup's name stem from its string catalog.
//
//     ShareLink(item: SetCSVFile(set: exportedSet), preview: SharePreview(...))
//     .draggable(RekordboxXMLFile(set: exportedSet))
//     .fileExporter(isPresented: ..., item: LibraryBackupFile(...), ...)

/// Writes an export to a file of its own, named as it should be shown and saved.
enum ExportFileWriter {
    /// Where the exports' folders go: one folder in the temporary directory, so the sweep touches nothing else.
    static var parent: URL {
        FileManager.default.temporaryDirectory.appending(path: ExportScratch.parentName, directoryHint: .isDirectory)
    }

    /// `data` in a new folder of `parent`, under `fileName`. The system copies the file out from there; each
    /// export gets its own folder, so two with the same name never collide, and `sweepOldFolders` clears it
    /// later (nothing says when the system is done with the copy).
    static func write(_ data: Data, named fileName: String) throws -> SentTransferredFile {
        let folder = parent.appending(path: ExportScratch.folderName(at: Date()), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: fileName, directoryHint: .notDirectory)
        try data.write(to: file, options: .atomic)
        return SentTransferredFile(file, allowAccessingOriginalFile: false)
    }

    /// At launch: removes the export folders more than a day old, which held a full backup for every share
    /// until the system cleared the temporary directory. Off the main actor; a failure is skipped.
    @concurrent
    static func sweepOldFolders() async {
        ExportScratch.sweep(in: parent)
    }
}

/// A set or chain exported as text in one format.
protocol SetExportFile: Transferable, Sendable {
    var set: ExportedSet { get }
    static var format: ExportFormat { get }
    /// The file's text, written as UTF-8.
    func contents() -> String
}

extension SetExportFile {
    /// `Friday.csv`: the set's name made safe, and the format's extension.
    var fileName: String {
        ExportFileName.name(for: set, as: Self.format)
    }

    static func fileRepresentation(_ type: UTType) -> FileRepresentation<Self> {
        FileRepresentation(exportedContentType: type) { item in
            try ExportFileWriter.write(Data(item.contents().utf8), named: item.fileName)
        }
    }
}

/// The set sheet, plain text (`.txt`). Its last line is "Made with Starhop:" and the set's share link
/// (`ShareMessage`): the card's own link when it's drawn, else one laid out from the set's songs and links, and
/// the App Store's campaign link only for a set with no songs.
struct SetSheetFile: SetExportFile {
    var set: ExportedSet
    var options = SetSheet.Options()
    /// The set's card's link, its stars where the card put them.
    var link: URL?
    /// The set as a link carries it, for when there's no card link yet.
    var shared: SharedSelection?

    static var format: ExportFormat { .setSheet }

    func contents() -> String {
        let link = link ?? shared.map { SharedLink.url(for: $0.placed()) }
            ?? ShareCardDetails.storeLink(providerToken: ShareCard.providerToken, campaign: "setsheet")
        return SetSheet.text(set, options: options, footer: ShareMessage.text(link))
    }

    static var transferRepresentation: some TransferRepresentation {
        fileRepresentation(.plainText)
    }
}

/// The set as CSV (`.csv`).
struct SetCSVFile: SetExportFile {
    var set: ExportedSet

    static var format: ExportFormat { .csv }

    func contents() -> String {
        SetCSV.csv(set)
    }

    static var transferRepresentation: some TransferRepresentation {
        fileRepresentation(.commaSeparatedText)
    }
}

/// The set as an M3U8 playlist (`.m3u8`, `public.m3u-playlist`).
struct SetM3U8File: SetExportFile {
    var set: ExportedSet
    var options = SetM3U8.Options()

    static var format: ExportFormat { .m3u8 }

    func contents() -> String {
        SetM3U8.playlist(set, options: options)
    }

    static var transferRepresentation: some TransferRepresentation {
        fileRepresentation(.m3uPlaylist)
    }
}

/// The set as rekordbox collection XML (`.xml`).
struct RekordboxXMLFile: SetExportFile {
    var set: ExportedSet
    var options = RekordboxXML.Options()

    static var format: ExportFormat { .rekordboxXML }

    func contents() -> String {
        RekordboxXML.document(set, options: options)
    }

    static var transferRepresentation: some TransferRepresentation {
        fileRepresentation(.xml)
    }
}

/// The whole library as a JSON backup (`.starhop.json`), which Open Backup reads on any of the three devices.
/// It reads the database when the system asks for the file, so the backup is the library as it is then.
struct LibraryBackupFile: Transferable, Sendable {
    let database: StarhopDatabase
    /// The words the file name starts with, from the string catalog ("Starhop backup").
    let nameStem: String
    /// When the backup was asked for: the day in its name, and its `exportedAt`.
    let date: Date

    init(database: StarhopDatabase, nameStem: String, date: Date = Date()) {
        self.database = database
        self.nameStem = nameStem
        self.date = date
    }

    /// `Starhop backup 2026-11-17.starhop.json`.
    var fileName: String {
        ExportFileName.backup(stem: nameStem, on: date)
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { item in
            try ExportFileWriter.write(try item.database.exporter.exportData(exportedAt: item.date), named: item.fileName)
        }
    }
}
