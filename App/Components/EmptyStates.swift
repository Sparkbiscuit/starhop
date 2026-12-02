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

/// Under an empty state's ways in, on iPad and the Mac: Add Songs' own drop line (`ImportDropLine`), 36pt under
/// the list, centred, the tray glyph and "Or drop a file anywhere in this window." (path-and-add.md, the group C
/// gate). The iPhone shows none, and keeps no room for it.
struct EmptyStateDropLine: View {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    var body: some View {
        if isShown {
            ImportDropLine()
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

/// The Map with no library (docs/design/m0-screens.md, States), the first screen a new user sees: the app's icon,
/// still, at the files' own 80 pt (docs/design/about-icon), "Your transitions, mapped.", the line under it, and the
/// ways in. Always night, like the map.
struct MapEmptyState: View {
    var body: some View {
        ContentUnavailableView {
            VStack(spacing: 22) {
                AppIconTile(size: 80)
                Text(.mapEmptyTitle)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            }
        } description: {
            Text(.mapEmptyMessage)
                .foregroundStyle(.ink2)
        } actions: {
            VStack(spacing: 0) {
                // The ways in, and last, Explore a Sample Sky (docs/design/sample-sky.md).
                AddChoices(offersSample: true)
                    .padding(.top, 6)
                EmptyStateDropLine()
            }
        }
        .scrollsWhenTall()
        .background(Color.nightNavy)
        .environment(\.colorScheme, .dark)
        .mapWindowToolbar()
    }
}

/// The Library with no songs: "No songs yet", the line under it, and the ways in. Follows the system
/// appearance.
struct LibraryEmptyState: View {
    var body: some View {
        ContentUnavailableView {
            Label {
                Text(.libraryEmptyTitle)
                    .font(.emptyStateTitle)
                    .foregroundStyle(.primary)
            } icon: {
                // The Library's own symbol, as every other empty list shows its section's (docs/design/about-icon).
                Image(systemName: AppSection.library.systemImage)
                    .foregroundStyle(.ink3)
            }
        } description: {
            Text(.libraryEmptyMessage)
                .foregroundStyle(.ink2)
        } actions: {
            VStack(spacing: 0) {
                AddChoices()
                    .padding(.top, 6)
                EmptyStateDropLine()
            }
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

/// The ways in (docs/design/path-and-add.md, Add Songs): Jot a Transition, Add from Apple Music…, Paste
/// Notes…, Import a File… (a Starhop backup, a rekordbox collection, a CSV playlist or music files) and, on
/// the Mac, Import from djay… with its non-affiliation line. One `WayInRow` each, type on the night grouped
/// by space, the same rows as onboarding's page 4. Add Songs lists them, and so do the Map's and the
/// Library's empty states, so the ways in look the same everywhere.
struct AddChoices: View {
    /// The empty Star Map's welcome: Explore a Sample Sky last (never in Add Songs or the empty Library).
    var offersSample = false

    @Environment(AppModel.self) private var app
    @Environment(ImportModel.self) private var importer
    @Environment(SampleSky.self) private var sampleSky: SampleSky?

    /// The column's width: 420pt at the default size, growing with the text up to the room there is.
    @ScaledMetric(relativeTo: .body) private var columnWidth: CGFloat = 420
    @Environment(\.addColumnLimit) private var limit

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(offersSample ? OnboardingWayIn.withSample : OnboardingWayIn.available, id: \.self) { way in
                WayInRow(
                    way: way,
                    identifier: "empty.\(way.rawValue)",
                    isWorking: way == .djay && importer.isBusy && importer.origin == .djay,
                    footnote: way == .djay ? .importHomeDjayNotAffiliated : nil
                ) {
                    open(way)
                }
                // Jot is always there; the others wait while a file or djay is being read.
                .disabled(way != .jot && importer.isBusy)
            }
        }
        // In an empty state the width is set, not taken from ContentUnavailableView's offer, which was only
        // the words' own width (250pt on iPhone): a line had nothing to spare, and the audit found "Add from
        // Apple Music…" clipped (2026-11-18). Elsewhere (the Add Songs page) it takes what's offered, up to
        // the column's width.
        .frame(width: limit.map { min($0, columnWidth) })
        .frame(maxWidth: limit == nil ? columnWidth : nil)
    }

    private func open(_ way: OnboardingWayIn) {
        switch way {
        case .jot: app.jot()
        case .appleMusic: app.isPlaylistImportPresented = true
        case .pasteNotes: app.isPasteNotesPresented = true
        case .screenshots: app.isScreenshotPickerPresented = true
        case .file: importer.presentImporter()
        case .djay:
            #if os(macOS)
            importer.importFromDjay()
            #endif
        case .sample:
            sampleSky?.explore()
        }
    }
}
