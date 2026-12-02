import StarhopCore
import SwiftUI

/// The pre-rendered image can open the system share sheet without building a sky on the tap.
struct ShareCardImage: CardFile {
    let card: ShareCard
    let image: CGImage
    let png: Data

    var fileName: String { ExportFileName.make(card.title, extension: "png", fallback: card.fallback) }

    var message: Text {
        Text(verbatim: String(localized: .shareCardMessage) + " " + card.link.absoluteString)
    }

    var preview: SharePreview<Image, Never> {
        SharePreview(Text(verbatim: card.title), image: Image(decorative: image, scale: ShareCard.scale))
    }

    func pngData() async throws -> Data { png }

    @MainActor
    static func render(_ card: ShareCard, in library: LibraryModel, notation: KeyNotation, locale: Locale) async -> ShareCardImage? {
        let layout = ShareCardLayout(card)
        // Only a set zooms out as far as it needs: a path (or chain) of any length keeps the 0.65x floor, so its
        // star names stay readable (the fresh review, 2026-12-01).
        let rendered = await CardRenderer.render(
            songIDs: card.songIDs, band: layout.band, showNames: card.isPath, zoomsOutFreely: !card.isPath,
            in: library, locale: locale, flag: "StarhopShareCard"
        ) { model, skyScale in
            ShareCardView(card: card, layout: layout, model: model, notation: notation, skyScale: skyScale)
        }
        return rendered.map { ShareCardImage(card: card, image: $0.image, png: $0.png) }
    }
}

extension ShareCard: RenderableCard {
    @MainActor
    static func render(_ card: ShareCard, in library: LibraryModel, notation: KeyNotation, locale: Locale) async -> ShareCardImage? {
        await ShareCardImage.render(card, in: library, notation: notation, locale: locale)
    }
}

typealias ShareCardRequest = CardRequest<ShareCard>
typealias PreparedShareCard = PreparedCard<ShareCard>
