import SwiftUI

/// Add Songs (docs/design/path-and-add.md, Add Songs): the ways in as a list of type on the night, the same
/// rows as onboarding's page 4 (`AddChoices`, `WayInRow`), in one centred column 420pt wide (growing with the
/// text at larger sizes, up to the room there is), sitting a third of the way down the page (the free room
/// above the column is half the room below it). No capsules, no gold fill and no drop box.
///
/// On iPad and the Mac, 36pt under the list, the drop line: the tray glyph and "Or drop a file anywhere in
/// this window." A file dropped anywhere on the window still imports through `RootView`'s drop destination,
/// with the existing drop overlay lighting the window while it's dragged over. While a file is read, the
/// import sheet's own in-progress state ("Reading the file…" with a spinner) takes the drop line's place,
/// once the read has taken 300ms, as the sheet comes up too. The iPhone has no drop line, only that state.
/// Import from djay shows its own spinner in its row.
struct ImportScreen: View {
    @Environment(ImportModel.self) private var importer

    /// The least room above and below the column.
    private static let edgeGap: CGFloat = 24

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    // Three springs, one above the column and two below: the column sits a third of the
                    // way down the free room, and never nearer an edge than `edgeGap`.
                    Spacer(minLength: Self.edgeGap)
                    column
                    Spacer(minLength: Self.edgeGap)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color.nightNavy)
        .navigationTitle(Text(.sectionAddSongs))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    /// The ways in, then the drop line (or the read under way) under them.
    private var column: some View {
        VStack(spacing: 0) {
            AddChoices()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("importHome.ways")
            ImportDropLine()
        }
        .padding(.horizontal, 20)
    }
}

/// Under the ways: on iPad and the Mac, "Or drop a file anywhere in this window." with the tray glyph, 14
/// `ink2`, centred, 36pt under the list. While a file is read, a spinner and "Reading the file…" in its
/// place, on every device (the old words fade out before the new ones fade in, with no frame showing two
/// texts). Nothing to tap: a drop goes anywhere on the window, and Import a File… is the row above. The Map's
/// and the Library's empty states show it under their ways too (`EmptyStateDropLine`).
struct ImportDropLine: View {
    @Environment(ImportModel.self) private var importer
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ScaledMetric(relativeTo: .subheadline) private var textSize: CGFloat = 14
    @ScaledMetric(relativeTo: .subheadline) private var glyphSize: CGFloat = 15
    #endif

    /// A file being read: Import from djay shows its own spinner in its row.
    private var isReading: Bool {
        importer.isBusy && importer.isReadingVisible && importer.origin != .djay
    }

    /// Where there's room for another app beside this one to drag a file from: a window regular across
    /// (as the empty states' drop hint).
    private var showsDropLine: Bool {
        #if os(macOS)
        true
        #else
        sizeClass == .regular
        #endif
    }

    var body: some View {
        ZStack {
            if isReading {
                reading
                    .transition(swap)
            } else if showsDropLine {
                dropLine
                    .transition(swap)
            }
        }
        .animation(swapAnimation, value: isReading)
        .frame(maxWidth: .infinity)
        .padding(.top, 36)
    }

    private var font: Font {
        #if os(macOS)
        .subheadline
        #else
        .system(size: textSize)
        #endif
    }

    private var dropLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "tray.and.arrow.down")
                #if os(iOS)
                .font(.system(size: glyphSize))
                #else
                .font(.subheadline)
                #endif
                .accessibilityHidden(true)
            Text(.importHomeDropAnywhere)
                .font(font)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.ink2)
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("importHome.dropLine")
    }

    /// The import sheet's own reading state.
    private var reading: some View {
        HStack(alignment: .center, spacing: 10) {
            ProgressView()
                .controlSize(.small)
            Text(importer.origin == .file ? LocalizedStringResource.importReadingFile : .importReading)
                .font(font)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.ink2)
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
    }

    private var swapAnimation: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .easeOut(duration: 0.1)
    }

    /// Out in 0.1s, then in over 0.15s; with Reduce Motion a plain 0.2s fade each way.
    private var swap: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .opacity.animation(.easeIn(duration: 0.15).delay(0.1)),
            removal: .opacity.animation(.easeOut(duration: 0.1))
        )
    }
}

#if DEBUG
#Preview("Dark") {
    NavigationStack {
        ImportScreen()
    }
    .environment(ImportModel(library: LibraryModel()))
    .environment(AppModel())
    .preferredColorScheme(.dark)
}

#Preview("Light") {
    NavigationStack {
        ImportScreen()
    }
    .environment(ImportModel(library: LibraryModel()))
    .environment(AppModel())
    .preferredColorScheme(.light)
}
#endif
