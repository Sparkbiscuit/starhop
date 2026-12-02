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
    /// The card's share link, its stars where the render put them.
    let link: URL

    var fileName: String { ExportFileName.make(card.title, extension: "png", fallback: card.fallback) }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { item in
            try ExportFileWriter.write(item.png, named: item.fileName)
        }
        .suggestedFileName { $0.fileName }
    }

    var message: Text {
        Text(verbatim: ShareMessage.text(link))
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
        // Only a set zooms out as far as it needs: a path (or chain) of any length keeps the 0.65x floor, so its
        // star names stay readable (the fresh review, 2026-12-01).
        let skyScale = model.setStillRoute(card.songIDs, in: layout.band, showNames: card.isPath, zoomsOutFreely: !card.isPath)
        // Each star's place on the card's map band, 0 to 1, for the link: the sky drawn at the render's scale.
        let band = layout.band
        let places = card.songIDs.map { id -> MapPoint? in
            guard let point = model.screenPoint(of: id), band.width > 0, band.height > 0 else { return nil }
            return MapPoint(
                x: (point.x * skyScale - band.minX) / band.width, y: (point.y * skyScale - band.minY) / band.height
            )
        }
        let link = card.link(places: Array(places.prefix(SharedLink.songLimit)), aspect: band.height / band.width, in: library)
        await model.prepareStillNebulae()
        guard !Task.isCancelled else { return nil }
        let view = ShareCardView(card: card, layout: layout, model: model, notation: notation, skyScale: skyScale)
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
            NSLog("StarhopShareCard: ImageRenderer %@, sky scale %.4f", String(describing: ContinuousClock.now - start), skyScale)
        }
        #endif
        guard let png = await encode(image), !Task.isCancelled else { return nil }
        return ShareCardImage(card: card, image: image, png: png, link: link)
    }

    @concurrent
    private static func encode(_ image: CGImage) async -> Data? {
        guard !Task.isCancelled else { return nil }
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

/// The revision refreshes the sky. The card and locale determine whether a preview can still be shared.
struct ShareCardRequest: Hashable {
    let card: ShareCard
    let libraryRevision: Int
    let locale: Locale
}

struct PreparedShareCard {
    let request: ShareCardRequest
    let notation: KeyNotation
    let image: ShareCardImage

    /// `ShareCardPreparation` invalidates the preview when the observed notation changes.
    func matching(_ request: ShareCardRequest?) -> ShareCardImage? {
        guard let request, request.card == self.request.card, request.locale == self.request.locale else { return nil }
        return image
    }
}

extension View {
    /// Attach to the page itself: toolbar and menu content may only be mounted when it is opened.
    func prepareShareCard(_ request: ShareCardRequest?, in library: LibraryModel, result: Binding<PreparedShareCard?>) -> some View {
        modifier(ShareCardPreparation(request: request, library: library, result: result))
    }
}

private struct ShareCardPreparation: ViewModifier {
    let request: ShareCardRequest?
    let library: LibraryModel
    @Binding var result: PreparedShareCard?
    @State private var notation: KeyNotation?

    /// What restarts a render: the card's rows, its locale and the key notation. Not the library's revision, which
    /// moves on every write: during sync or key finding it would cancel each render before it finished, and Share
    /// would stay off until the writes stopped. The sky behind the card catches up the next time the page opens.
    private struct RenderRequest: Equatable {
        let card: ShareCardRequest
        let notation: KeyNotation

        static func == (a: Self, b: Self) -> Bool {
            a.card.card == b.card.card && a.card.locale == b.card.locale && a.notation == b.notation
        }
    }

    func body(content: Content) -> some View {
        let database = library.database
        let renderRequest = request.flatMap { request in notation.map { RenderRequest(card: request, notation: $0) } }
        content
            .task(id: database.map { ObjectIdentifier($0.writer) }) {
                guard let database else { return }
                let settings = database.settings.observe().removeDuplicates()
                    .values(in: database.reader, bufferingPolicy: .bufferingNewest(1))
                do {
                    for try await value in settings {
                        guard !Task.isCancelled else { return }
                        if result?.notation != value.keyNotation { result = nil }
                        notation = value.keyNotation
                    }
                } catch {
                    // The library closed while the page was preparing the card.
                }
            }
            .task(id: renderRequest) {
                guard let renderRequest else { return }
                let request = renderRequest.card
                let keyNotation = renderRequest.notation
                // Wait for library updates to settle, then retry transient render failures twice.
                for delay in [Duration.milliseconds(400), .seconds(1), .seconds(3)] {
                    do { try await Task.sleep(for: delay) } catch { return }
                    guard let image = await ShareCardImage.render(
                        request.card, in: library, notation: keyNotation, locale: request.locale
                    ) else { continue }
                    guard !Task.isCancelled, notation == keyNotation else { return }
                    result = PreparedShareCard(request: request, notation: keyNotation, image: image)
                    return
                }
            }
    }
}
