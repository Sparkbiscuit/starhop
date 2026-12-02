import CoreTransferable
import ImageIO
import StarhopCore
import SwiftUI
import UniformTypeIdentifiers

/// The pre-rendered image can open the system share sheet without building a sky on the tap.
struct ShareCardImage: Transferable {
    let card: ShareCard
    let image: CGImage
    let png: Data

    var fileName: String { ExportFileName.make(card.title, extension: "png", fallback: card.fallback) }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { item in
            try ExportFileWriter.write(item.png, named: item.fileName)
        }
        .suggestedFileName { $0.fileName }
    }

    var message: Text {
        Text(verbatim: String(localized: .shareCardMessage) + " " + ShareCard.storeLink.absoluteString)
    }

    var preview: SharePreview<Image, Never> {
        SharePreview(Text(verbatim: card.title), image: Image(decorative: image, scale: ShareCard.scale))
    }

    @MainActor
    static func render(_ card: ShareCard, in library: LibraryModel, notation: KeyNotation, locale: Locale) async -> ShareCardImage? {
        let layout = ShareCardLayout(card)
        let model = StarMapSnapshot.model(
            library: library, device: .pad, viewport: MapViewport(size: ShareCard.size), scale: ShareCard.scale, still: true
        )
        guard await StarMapSnapshot.place(model, seconds: 60) else { return nil }
        await StarMapSnapshot.light(card.songIDs, on: model, in: layout.band, showNames: card.isPath)
        guard !Task.isCancelled else { return nil }
        let view = ShareCardView(card: card, layout: layout, model: model, notation: notation)
            .environment(\.colorScheme, .dark)
            .environment(\.dynamicTypeSize, .large)
            .environment(\.displayScale, ShareCard.scale)
            .environment(\.locale, locale)
            .environment(\.layoutDirection, .leftToRight)
        let renderer = ImageRenderer(content: view)
        renderer.scale = ShareCard.scale
        renderer.proposedSize = ProposedViewSize(ShareCard.size)
        renderer.isOpaque = true
        #if DEBUG
        let start = ContinuousClock.now
        #endif
        guard let image = renderer.cgImage else { return nil }
        #if DEBUG
        if DebugFlags.string("StarhopShareCard") != nil {
            NSLog("StarhopShareCard: ImageRenderer %@", String(describing: ContinuousClock.now - start))
        }
        #endif
        guard let png = await encode(image), !Task.isCancelled else { return nil }
        return ShareCardImage(card: card, image: image, png: png)
    }

    @concurrent
    private static func encode(_ image: CGImage) async -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

/// Ties the preview to the exact running order, sky and locale it was rendered from.
struct ShareCardRequest: Hashable {
    let card: ShareCard
    let libraryRevision: Int
    let locale: Locale
}

struct PreparedShareCard {
    let request: ShareCardRequest
    let image: ShareCardImage

    func matching(_ request: ShareCardRequest?) -> ShareCardImage? {
        request == self.request ? image : nil
    }
}

extension View {
    /// Attach to the page itself: toolbar and menu content may only be mounted when it is opened.
    func prepareShareCard(_ request: ShareCardRequest?, in library: LibraryModel, result: Binding<PreparedShareCard?>) -> some View {
        task(id: request) {
            if result.wrappedValue?.request != request { result.wrappedValue = nil }
            guard let request, let database = library.database else { return }
            let settings = database.settings.observe().removeDuplicates()
                .values(in: database.reader, bufferingPolicy: .bufferingNewest(1))
            var previousNotation: KeyNotation?
            do {
                for try await value in settings {
                    let notation = value.keyNotation
                    guard notation != previousNotation else { continue }
                    previousNotation = notation
                    result.wrappedValue = nil
                    let image = await ShareCardImage.render(request.card, in: library, notation: notation, locale: request.locale)
                    guard !Task.isCancelled else { return }
                    result.wrappedValue = image.map { PreparedShareCard(request: request, image: $0) }
                }
            } catch {
                // The library closed while the page was preparing the card.
            }
        }
    }
}
