import CoreTransferable
import ImageIO
import StarhopCore
import SwiftUI
import UniformTypeIdentifiers

// What the share card and the pair card share (share-card.md; pair-card.md): one 360 × 640 picture drawn at
// 3x on a sky of its own, a PNG for the share sheet, and the page rendering it ahead so Share opens at once.

/// A card drawn and encoded.
struct RenderedCard {
    let image: CGImage
    let png: Data
}

@MainActor
enum CardRenderer {
    /// Places a sky of its own for the library (never the live Star Map's, which mustn't move), lights `songIDs`
    /// as a path framed into `band` (`NetworkModel.setStillRoute`), and draws `content` over it at 3x. `content`
    /// gets the sky and the camera's zoom, which everything the chart draws scales with (`outputScale`), the
    /// names too unless they keep their 1x size below it (`namesKeepSize`, the pair card). A name takes up to
    /// `nameLineLimit` lines, or as many as it needs with none (the pair card). Runs with the Debug flag `flag` log
    /// the renderer's time.
    static func render<Content: View>(
        songIDs: [String], band: CGRect, showNames: Bool, zoomsOutFreely: Bool, namesKeepSize: Bool = false,
        nameLineLimit: Int? = NetworkLabels.cardLineLimit,
        in library: LibraryModel, locale: Locale, flag: String,
        onPlaced: (NetworkModel, CGFloat) -> Void = { _, _ in },
        @ViewBuilder content: (NetworkModel, CGFloat) -> Content
    ) async -> RenderedCard? {
        await render(
            in: library, locale: locale, flag: flag,
            frame: {
                $0.setStillRoute(
                    songIDs, in: band, showNames: showNames, zoomsOutFreely: zoomsOutFreely, namesKeepSize: namesKeepSize,
                    nameLineLimit: nameLineLimit
                )
            },
            onPlaced: onPlaced, content: content
        )
    }

    /// As above, with the sky lit and framed by `frame` (a `NetworkModel.setStill…` call), which returns the
    /// picture's scale: the week card lights a week over the whole library (`setStillWeek`).
    static func render<Content: View>(
        in library: LibraryModel, locale: Locale, flag: String,
        frame: (NetworkModel) -> CGFloat,
        onPlaced: (NetworkModel, CGFloat) -> Void = { _, _ in },
        @ViewBuilder content: (NetworkModel, CGFloat) -> Content
    ) async -> RenderedCard? {
        let model = StarMapSnapshot.model(
            library: library, device: .pad, viewport: MapViewport(size: ShareCard.size), scale: ShareCard.scale, still: true
        )
        guard await StarMapSnapshot.place(model, seconds: 60) else { return nil }
        let skyScale = frame(model)
        // Where the stars landed, for a share link that carries their places (share-links.md).
        onPlaced(model, skyScale)
        await model.prepareStillNebulae()
        guard !Task.isCancelled else { return nil }
        // Always the night, at one text size, left to right: a picture for other people (share-card.md, Format).
        let view = content(model, skyScale)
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
        if DebugFlags.string(flag) != nil {
            NSLog(
                "%@: ImageRenderer %@, sky scale %.4f, the picture's zoom %.4f", flag,
                String(describing: ContinuousClock.now - start), skyScale, model.projectionZoom * skyScale
            )
        }
        #endif
        guard let png = await encode(image), !Task.isCancelled else { return nil }
        return RenderedCard(image: image, png: png)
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

// MARK: - The file

/// A card as a PNG file for the share sheet, with the words that go with it.
protocol CardFile: Transferable {
    associatedtype PreviewImage: Transferable

    var fileName: String { get }
    /// The text sent with the picture: a line and the link.
    var message: Text { get }
    var preview: SharePreview<PreviewImage, Never> { get }
    /// The picture's PNG: rendered ahead, or when the share sheet asks for the file.
    func pngData() async throws -> Data
}

extension CardFile {
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { (item: Self) in
            try ExportFileWriter.write(try await item.pngData(), named: item.fileName)
        }
        .suggestedFileName { (item: Self) in item.fileName }
    }
}

/// The Share glyph for a card (Find a Path's, rendered ahead; the transition page's pair card, rendered
/// when a destination asks): off until there's a file, then the system share sheet with the card, its title and
/// its message. VoiceOver "Share", help "Share as an image" (share-card.md, Sharing it).
struct CardShareButton<File: CardFile>: View {
    let file: File?
    let identifier: String

    var body: some View {
        Group {
            if let file {
                ShareLink(item: file, message: file.message, preview: file.preview) {
                    Image(systemName: "square.and.arrow.up")
                }
            } else {
                Button {} label: { Image(systemName: "square.and.arrow.up") }
                    .disabled(true)
            }
        }
        .accessibilityLabel(Text(.shareSet))
        .help(Text(.shareCardShareHelp))
        .accessibilityIdentifier(identifier)
    }
}

// MARK: - Rendering ahead

/// What a card shows, and how it renders for the share sheet.
protocol RenderableCard: Hashable {
    associatedtype Rendered

    @MainActor
    static func render(_ card: Self, in library: LibraryModel, notation: KeyNotation, locale: Locale) async -> Rendered?
}

/// The revision refreshes the sky. The card and locale determine whether a preview can still be shared.
struct CardRequest<Card: RenderableCard>: Hashable {
    let card: Card
    let libraryRevision: Int
    let locale: Locale
}

struct PreparedCard<Card: RenderableCard> {
    let request: CardRequest<Card>
    let notation: KeyNotation
    let image: Card.Rendered

    /// `CardPreparation` invalidates the preview when the observed notation changes.
    func matching(_ request: CardRequest<Card>?) -> Card.Rendered? {
        guard let request, request.card == self.request.card, request.locale == self.request.locale else { return nil }
        return image
    }
}

extension View {
    /// Attach to the page itself: toolbar and menu content may only be mounted when it is opened.
    func prepareShareCard<Card: RenderableCard>(
        _ request: CardRequest<Card>?, in library: LibraryModel, result: Binding<PreparedCard<Card>?>
    ) -> some View {
        modifier(CardPreparation(request: request, library: library, result: result))
    }
}

private struct CardPreparation<Card: RenderableCard>: ViewModifier {
    let request: CardRequest<Card>?
    let library: LibraryModel
    @Binding var result: PreparedCard<Card>?
    @State private var notation: KeyNotation?

    /// What restarts a render: the card's rows, its locale and the key notation. Not the library's revision, which
    /// moves on every write: during sync or key finding it would cancel each render before it finished, and Share
    /// would stay off until the writes stopped. The sky behind the card catches up the next time the page opens.
    private struct RenderRequest: Equatable {
        let card: CardRequest<Card>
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
                    guard let image = await Card.render(
                        request.card, in: library, notation: keyNotation, locale: request.locale
                    ) else { continue }
                    guard !Task.isCancelled, notation == keyNotation else { return }
                    result = PreparedCard(request: request, notation: keyNotation, image: image)
                    return
                }
            }
    }
}
