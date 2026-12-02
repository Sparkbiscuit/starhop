import CoreGraphics
import ImageIO
import StarhopSources
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import PhotosUI
#endif

/// Read Screenshots (docs/design/screenshot-import.md): screenshots of a playlist or tracklist, read on the
/// device into lines Paste Notes understands (`ScreenshotReader`), then Paste Notes' review. This holds the
/// reading's state for `PasteNotesModel`, the row of thumbnails, the picker, and the paste and drop helpers.
///
/// The ways in: Add Songs' row, the Add and File menus and onboarding's page 4 (the picker, up to ten), images
/// dropped on the window on iPad and the Mac, and an image pasted with Paste Notes' Paste button.
struct ScreenshotReading: Equatable {
    struct Shot: Identifiable, Equatable {
        enum State: Equatable {
            case waiting
            case reading
            /// Read, with this many rows found.
            case read(Int)
        }

        let id: Int
        var thumbnail: CGImage?
        var state: State

        var isUnread: Bool { state == .read(0) }

        static func == (a: Shot, b: Shot) -> Bool {
            a.id == b.id && a.state == b.state && (a.thumbnail == nil) == (b.thumbnail == nil)
        }
    }

    var shots: [Shot]
    /// What they read as, once every screenshot is read.
    var songs: ScreenshotSongs?

    /// The screenshot being read, counting from 1, for "Reading 2 of 3".
    var readingNumber: Int? {
        shots.firstIndex { $0.state == .reading }.map { $0 + 1 }
    }

    /// Every screenshot is read and none had songs.
    var foundNothing: Bool { songs?.songs.isEmpty == true }

    /// The most screenshots one reading takes (the spec's picker limit).
    static let limit = 10

    /// A thumbnail 72 pt tall at 3x, decoded small so ten of them cost little.
    nonisolated static func thumbnail(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 480,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Reads one screenshot's rows, off the main actor. A picture that isn't an image reads as nothing.
    @concurrent
    nonisolated static func rows(_ data: Data) async -> [ScreenshotRow] {
        guard let image = ScreenshotReader.image(from: data) else { return [] }
        return (try? await ScreenshotReader.rows(in: image)) ?? []
    }

    @concurrent
    nonisolated static func thumbnails(_ images: [Data]) async -> [CGImage?] {
        images.map(thumbnail)
    }
}

// MARK: - The thumbnails

/// The screenshots in a row at the sheet's top: 72 pt tall, 20 pt margins, 8 pt apart, corners 8 pt,
/// scrolling sideways past the width. Each is dimmed to 40% until it's read; the one being read has a thin
/// `ink2` line sweeping down it (0.8 s, then again), the only motion here; one that read nothing stays dimmed
/// with `exclamationmark.circle` on its corner. Under them, `count` in 15 pt `ink2`.
struct ScreenshotStrip: View {
    let shots: [ScreenshotReading.Shot]
    let count: Text?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(shots) { shot in
                        ScreenshotThumbnail(shot: shot)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollIndicators(.hidden)
            .frame(height: 72)
            if let count {
                count
                    .font(.subheadline)
                    .foregroundStyle(.ink2)
                    .monospacedDigit()
                    .padding(.horizontal, 20)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ScreenshotThumbnail: View {
    let shot: ScreenshotReading.Shot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isDimmed: Bool {
        switch shot.state {
        case .waiting, .reading: true
        case let .read(rows): rows == 0
        }
    }

    var body: some View {
        picture
            .frame(height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .opacity(isDimmed ? 0.4 : 1)
            .overlay {
                if shot.state == .reading { sweep }
            }
            .overlay(alignment: .topTrailing) {
                if shot.isUnread {
                    Image(systemName: "exclamationmark.circle")
                        .font(.caption)
                        .foregroundStyle(.ink2)
                        .padding(4)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(shot.isUnread ? Text(.screenshotsUnreadSpoken) : Text(verbatim: ""))
            .accessibilityHidden(!shot.isUnread)
    }

    @ViewBuilder
    private var picture: some View {
        if let thumbnail = shot.thumbnail {
            Image(decorative: thumbnail, scale: 1)
                .resizable()
                .aspectRatio(contentMode: .fit)
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.surface1)
                .aspectRatio(0.46, contentMode: .fit)
        }
    }

    /// A thin line going down the picture every 0.8 s; still, at the middle, with Reduce Motion.
    private var sweep: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            GeometryReader { proxy in
                let phase = reduceMotion ? 0.5 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.8) / 0.8
                Rectangle()
                    .fill(Color.ink2)
                    .frame(height: 1)
                    .offset(y: proxy.size.height * phase)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .allowsHitTesting(false)
    }
}

// MARK: - Choosing

extension View {
    /// The screenshot picker: Photos on iPhone and iPad (images only, up to ten, in the order picked; it runs
    /// outside the app, so there's no photo library permission to ask), an image open panel on the Mac.
    /// `onPick` gets the images' data, in order.
    func screenshotPicker(isPresented: Binding<Bool>, onPick: @escaping ([Data]) -> Void) -> some View {
        modifier(ScreenshotPicker(isPresented: isPresented, onPick: onPick))
    }
}

private struct ScreenshotPicker: ViewModifier {
    @Binding var isPresented: Bool
    let onPick: ([Data]) -> Void
    #if os(iOS)
    @State private var selection: [PhotosPickerItem] = []
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .photosPicker(
                isPresented: $isPresented, selection: $selection, maxSelectionCount: ScreenshotReading.limit,
                selectionBehavior: .ordered, matching: .images, preferredItemEncoding: .current
            )
            .onChange(of: selection) { _, items in
                guard !items.isEmpty else { return }
                selection = []
                Task {
                    var images: [Data] = []
                    for item in items {
                        if let data = try? await item.loadTransferable(type: Data.self) { images.append(data) }
                    }
                    if !images.isEmpty { onPick(images) }
                }
            }
        #else
        // A picker on a view of its own: the window's file importer is Import's.
        content
            .background {
                Color.clear
                    .fileImporter(isPresented: $isPresented, allowedContentTypes: [.image], allowsMultipleSelection: true) { result in
                        guard case let .success(urls) = result else { return }
                        let images = ScreenshotFiles.data(urls)
                        if !images.isEmpty { onPick(images) }
                    }
            }
        #endif
    }
}

/// Image files picked, dropped or opened.
enum ScreenshotFiles {
    /// The files that are images.
    static func images(in urls: [URL]) -> [URL] {
        urls.filter { url in
            url.isFileURL && (UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false)
        }
    }

    /// The first ten files' data, read inside their security scope.
    static func data(_ urls: [URL]) -> [Data] {
        urls.prefix(ScreenshotReading.limit).compactMap { url in
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            return try? Data(contentsOf: url)
        }
    }
}

/// What a paste holds: text, or images (a screenshot just taken).
enum PastedItems {
    static let types: [UTType] = [.plainText, .image]

    /// Text wins when there's any, as before; otherwise the images, in order.
    @MainActor
    static func load(_ providers: [NSItemProvider], text: @escaping @MainActor (String) -> Void, images: @escaping @MainActor ([Data]) -> Void) {
        let texts = providers.filter { $0.canLoadObject(ofClass: NSString.self) && !$0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        if !texts.isEmpty {
            Task {
                var strings: [String] = []
                for provider in texts {
                    if let string = await provider.loadString() { strings.append(string) }
                }
                let joined = strings.joined(separator: "\n")
                if !joined.isEmpty { text(joined) }
            }
            return
        }
        let pictures = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }
        guard !pictures.isEmpty else { return }
        Task {
            var loaded: [Data] = []
            for provider in pictures.prefix(ScreenshotReading.limit) {
                if let data = await provider.loadImageData() { loaded.append(data) }
            }
            if !loaded.isEmpty { images(loaded) }
        }
    }
}

// On the main actor, where the paste's providers are: the loads call back elsewhere, with Sendable values.
@MainActor
private extension NSItemProvider {
    func loadString() async -> String? {
        await withCheckedContinuation { continuation in
            _ = loadObject(ofClass: NSString.self) { object, _ in
                continuation.resume(returning: (object as? NSString).map(String.init))
            }
        }
    }

    func loadImageData() async -> Data? {
        await withCheckedContinuation { continuation in
            _ = loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                continuation.resume(returning: data)
            }
        }
    }
}
