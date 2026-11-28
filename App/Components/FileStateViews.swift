import StarhopCore
import StarhopStore
import SwiftUI
import UniformTypeIdentifiers

/// A song's music file in words (docs/design/analyzer-states.md): the Song page's line, the Couldn't Read
/// list's short reasons, and the two actions.
enum FileStateWords {
    /// The line under the Song page's numbers for a state that has its own (6 to 11), or nil.
    static func line(_ state: LocalFileState) -> LocalizedStringResource? {
        switch state {
        case .notFound: .fileNotFound
        case .damaged: .fileDamaged
        case .protected: .fileProtected
        case .tooLong: .fileTooLong
        case .noTempo: noTempoLine
        case .inCloud: .fileInCloud
        case .reading, .waiting, .read: nil
        }
    }

    /// The BPM tile is a menu: tapped on iPhone and iPad, clicked on the Mac (as the Song page's other lines).
    private static var noTempoLine: LocalizedStringResource {
        #if os(macOS)
        .fileNoTempoClick
        #else
        .fileNoTempo
        #endif
    }

    /// The short reason after the artist in the Couldn't Read list: "Dom Dolla · File not found".
    static func reason(_ state: LocalFileState) -> LocalizedStringResource? {
        switch state {
        case .notFound: .fileReasonNotFound
        case .damaged: .fileReasonDamaged
        case .protected: .fileReasonProtected
        case .tooLong: .fileReasonTooLong
        default: nil
        }
    }

    /// The action as a link on the Song page.
    static func link(_ action: LocalFileState.Action) -> LocalizedStringResource {
        switch action {
        case .readAgain: .fileReadAgain
        case .locate: .fileLocate
        }
    }

    /// The action in a menu, where "Read Again" alone wouldn't say what's read.
    static func menuTitle(_ action: LocalFileState.Action) -> LocalizedStringResource {
        switch action {
        case .readAgain: .fileReadFileAgain
        case .locate: .fileLocate
        }
    }

    static func systemImage(_ action: LocalFileState.Action) -> String {
        switch action {
        case .readAgain: "arrow.clockwise"
        case .locate: "magnifyingglass"
        }
    }
}

/// What a song's file offers right now, and doing it: Read Again (state 7, with a bookmark to find the file
/// by) or Locate File… (state 10), else nothing.
@MainActor
enum FileActions {
    static func available(for song: Song, files: FullTrackQueue?) -> LocalFileState.Action? {
        guard let files, let action = files.fileState(for: song)?.action else { return nil }
        switch action {
        case .readAgain: return files.canReadAgain(song) ? .readAgain : nil
        case .locate: return .locate
        }
    }

    static func perform(_ action: LocalFileState.Action, on song: Song, files: FullTrackQueue, library: LibraryModel, app: AppModel?) {
        switch action {
        case .readAgain:
            guard let database = library.database else { return }
            files.readAgain(song, in: database)
        case .locate:
            app?.locatingFileSongID = song.id
        }
    }
}

/// The song's file action in a menu (its context menu, the Mac's Song menu), only while it applies: "Read
/// File Again" or "Locate File…".
struct SongFileMenuItem: View {
    let song: Song
    let files: FullTrackQueue?
    let library: LibraryModel
    let app: AppModel?

    var body: some View {
        if let files, let action = FileActions.available(for: song, files: files) {
            Button {
                FileActions.perform(action, on: song, files: files, library: library, app: app)
            } label: {
                Label { Text(FileStateWords.menuTitle(action)) } icon: { Image(systemName: FileStateWords.systemImage(action)) }
            }
        }
    }
}

/// Locate File… (docs/design/analyzer-states.md, 10): the system's picker for audio files, a sheet on the
/// window on the Mac, opening in the folder the file was last in where the platform allows. A pick points
/// the song's file at it (its bookmark made while the picker's scope is held) and reads it first; Cancel
/// leaves everything as it was. Its own view, so it never takes the place of the import's file picker.
struct LocateFilePicker: View {
    let app: AppModel

    @Environment(LibraryModel.self) private var library
    @Environment(FullTrackQueue.self) private var fileReading: FullTrackQueue?

    var body: some View {
        let song = app.locatingFileSongID.flatMap { library.song($0) }
        Color.clear
            .fileImporter(isPresented: isPresented, allowedContentTypes: [.audio]) { result in
                guard case let .success(url) = result, let song, let fileReading, let database = library.database else { return }
                fileReading.locate(song, at: url, in: database)
            }
            .fileDialogDefaultDirectory(song.flatMap { fileReading?.lastFolder(of: $0) })
            .accessibilityHidden(true)
    }

    private var isPresented: Binding<Bool> {
        Binding(
            get: { app.locatingFileSongID != nil },
            set: { if !$0 { app.locatingFileSongID = nil } }
        )
    }
}

/// One line under the Song page's numbers: the words, `.caption` in `ink2`, and where an action can change
/// the outcome, its `goldText` link after them on the same line, or under them when the line is full (at
/// accessibility sizes, and in narrow columns). The words are a plain text element; the link is a button with
/// its own words.
struct StatFileLine: View {
    let words: LocalizedStringResource
    var action: LocalFileState.Action?
    var id: String
    /// A link of the line's own instead of a file action's: "Tap Tempo…" after "No steady beat in the
    /// preview".
    var linkWords: LocalizedStringResource? = nil
    var linkID: String? = nil
    var perform: () -> Void = {}

    private var link: (words: LocalizedStringResource, id: String)? {
        if let action {
            return (FileStateWords.link(action), action == .readAgain ? "stat.file.readAgain" : "stat.file.locate")
        }
        if let linkWords { return (linkWords, linkID ?? id + ".link") }
        return nil
    }

    var body: some View {
        if let link {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    text.fixedSize()
                    button(link)
                }
                VStack(alignment: .leading, spacing: 0) {
                    text.fixedSize(horizontal: false, vertical: true)
                    button(link)
                }
            }
        } else {
            text.fixedSize(horizontal: false, vertical: true)
        }
    }

    private var text: some View {
        Text(words)
            .font(.caption)
            .foregroundStyle(.ink2)
            .accessibilityIdentifier(id)
    }

    private func button(_ link: (words: LocalizedStringResource, id: String)) -> some View {
        Button(action: perform) {
            // Hugging its words across, 44pt tall for the finger (a caption's line is about 16).
            Text(link.words)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.goldText)
        .accessibilityIdentifier(link.id)
    }
}
