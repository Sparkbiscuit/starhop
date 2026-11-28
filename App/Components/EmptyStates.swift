import SwiftUI
#if os(iOS)
import UIKit
#endif

extension Font {
    /// An empty state's title: 22pt bold on every platform (the Mac's `.title2` is 17pt).
    static var emptyStateTitle: Font {
        #if os(macOS)
        .title.bold()
        #else
        .title2.bold()
        #endif
    }
}

/// Import a File…: the gold button on the Import page (goldInk on starGold, never white on gold). It opens
/// the file picker, which takes backups, rekordbox collections, CSV playlists and music files.
struct OpenBackupProminentButton: View {
    @Environment(ImportModel.self) private var importer

    var body: some View {
        Button {
            importer.presentImporter()
        } label: {
            Label {
                Text(.addImportFile)
            } icon: {
                Image(systemName: "square.and.arrow.down")
            }
            .font(.body.weight(.semibold))
            .foregroundStyle(.goldInk)
            .padding(.horizontal, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(.starGold)
        .controlSize(.large)
    }
}

/// Open Backup… as a toolbar button: the icon, with the words as its label and tooltip.
struct OpenBackupToolbarButton: View {
    @Environment(ImportModel.self) private var importer

    var body: some View {
        Button {
            importer.presentImporter()
        } label: {
            Label {
                Text(.actionOpenBackup)
            } icon: {
                Image(systemName: "square.and.arrow.down")
            }
        }
        .help(Text(.actionOpenBackup))
    }
}

/// "Or drop the file here." under an empty state's message, on iPad and the Mac.
struct DropHint: View {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var body: some View {
        if isShown {
            Text(.emptyDropHint)
        }
    }

    /// Where there's room for another app beside this one to drag a file from: a window regular across.
    private var isShown: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }
}

/// The Map with no library (docs/design/m0-screens.md, States): the mark with its hop drawing on once,
/// "Your transitions, mapped.", the line under it, and one gold button. Always night, like the map.
struct MapEmptyState: View {
    var body: some View {
        ContentUnavailableView {
            VStack(spacing: 22) {
                StarhopMark(animated: true)
                Text(.mapEmptyTitle)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            }
        } description: {
            VStack(spacing: 6) {
                Text(.mapEmptyMessage)
                DropHint()
            }
            .foregroundStyle(.ink2)
        } actions: {
            AddChoices()
                .padding(.top, 6)
        }
        .scrollsWhenTall()
        .background(Color.nightNavy)
        .environment(\.colorScheme, .dark)
        .mapWindowToolbar()
    }
}

/// The Library with no songs: "No songs yet", the line under it, and the gold button. Follows the system
/// appearance.
struct LibraryEmptyState: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text(.libraryEmptyTitle)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            } icon: {
                // The hop, unlit: nothing charted here yet (desk 2026-11-17-whole-app, item 9).
                StarhopMark(animated: false, size: 56, lit: false)
            }
        } description: {
            VStack(spacing: 6) {
                Text(.libraryEmptyMessage)
                DropHint()
            }
            .foregroundStyle(.ink2)
        } actions: {
            AddChoices()
                .padding(.top, 6)
        }
        .scrollsWhenTall()
        .background(Color.nightNavy)
    }
}

private extension View {
    /// An empty state with the ways in: centred in the page, and scrolling once larger text makes it taller
    /// than the page. In a fixed height, ContentUnavailableView kept the mark, the words and the Add column
    /// from growing with Dynamic Type (the audit, 2026-11-18: every word on first launch "partially
    /// unsupported", the line under the title clipped). The Add column is told the page's width, less
    /// ContentUnavailableView's own 32pt a side, as the most it may take (`addColumnLimit`); any wider and
    /// the view outgrew the page at larger sizes and sat off centre.
    func scrollsWhenTall() -> some View {
        GeometryReader { proxy in
            ScrollView {
                environment(\.addColumnLimit, max(0, proxy.size.width - 64))
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

extension EnvironmentValues {
    /// The most the Add column may take, where its container offers it only its words' own width
    /// (ContentUnavailableView's actions); nil where the container's offer is the room there is.
    @Entry var addColumnLimit: CGFloat? = nil
}

/// The database didn't open: "Your library didn't open" and Try Again.
struct LibraryFailedState: View {
    @Environment(LibraryModel.self) private var library

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(.libraryFailedTitle)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            } icon: {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(.ink3)
            }
        } actions: {
            Button {
                library.reopen()
            } label: {
                Text(.actionTryAgain)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nightNavy)
    }
}

/// A spinner that appears only once loading has taken 300ms, so a quick load shows nothing.
struct DelayedProgressView: View {
    @State private var isShown = false

    var body: some View {
        ZStack {
            if isShown {
                ProgressView()
                    .controlSize(.large)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            withAnimation(.easeOut(duration: 0.2)) { isShown = true }
        }
    }
}

#if DEBUG
#Preview("Map, dark") {
    MapEmptyState()
        .environment(ImportModel(library: LibraryModel()))
        .preferredColorScheme(.dark)
}

#Preview("Map, light") {
    MapEmptyState()
        .environment(ImportModel(library: LibraryModel()))
        .preferredColorScheme(.light)
}

#Preview("Library, dark") {
    LibraryEmptyState()
        .environment(ImportModel(library: LibraryModel()))
        .preferredColorScheme(.dark)
}

#Preview("Library, light") {
    LibraryEmptyState()
        .environment(ImportModel(library: LibraryModel()))
        .preferredColorScheme(.light)
}
#endif

/// An empty library's ways in (docs/design/navigation.md, Empty and first launch): Jot a Transition leads,
/// then Apple Music, Paste Notes, djay on the Mac, and a file: a Starhop backup, a rekordbox collection, a
/// CSV playlist or music files.
struct AddChoices: View {
    @Environment(AppModel.self) private var app
    @Environment(ImportModel.self) private var importer

    /// The column's width: 320pt at the default size, growing with the text up to the room there is.
    @ScaledMetric(relativeTo: .body) private var columnWidth: CGFloat = 320
    @Environment(\.addColumnLimit) private var limit

    var body: some View {
        VStack(spacing: 10) {
            Button {
                app.jot()
            } label: {
                Label { Text(.jotTitle) } icon: { Image(systemName: "square.and.pencil") }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.goldInk)
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.glassProminent)
            .tint(.starGold)
            .controlSize(.large)
            .accessibilityIdentifier("empty.jot")
            Group {
                choice(.addFromAppleMusic, symbol: "music.note.list") { app.isPlaylistImportPresented = true }
                choice(.addPasteNotes, symbol: "note.text") { app.isPasteNotesPresented = true }
                choice(.addImportFile, symbol: "doc") { importer.presentImporter() }
                #if os(macOS)
                choice(.addFromDjay, symbol: "dial.medium") { importer.importFromDjay() }
                #endif
            }
            .disabled(importer.isBusy)
        }
        // One column, every button its full width, so the glyphs line up (usability-1 gate, 3). The order
        // matches File's and the Add Songs page's: Jot, Apple Music, Paste Notes, a file, djay.
        // In an empty state the width is set, not taken from ContentUnavailableView's offer, which was only
        // the words' own width (250pt on iPhone): a label had nothing to spare, and the audit found "Add from
        // Apple Music…" clipped (2026-11-18). Elsewhere (the Add Songs page) it takes what's offered, up to
        // the column's width.
        .frame(width: limit.map { min($0, columnWidth) })
        .frame(maxWidth: limit == nil ? columnWidth : nil)
    }

    private func choice(_ title: LocalizedStringResource, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title) } icon: { Image(systemName: symbol) }
                .font(.body.weight(.medium))
                .padding(.horizontal, 18)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        }
        // Secondary: surface2, ink1 words, a gold glyph. Jot is the one gold fill here.
        .buttonStyle(.secondary)
    }
}
