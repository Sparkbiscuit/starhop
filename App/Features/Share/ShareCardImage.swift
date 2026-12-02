import StarhopCore
import SwiftUI

/// The pre-rendered image can open the system share sheet without building a sky on the tap.
struct ShareCardImage: CardFile {
    let card: ShareCard
    let image: CGImage
    let png: Data
    /// The card's share link, its stars where the render put them.
    let link: URL

    var fileName: String { ExportFileName.make(card.title, extension: "png", fallback: card.fallback) }

    var message: Text {
        Text(verbatim: ShareMessage.text(link))
    }

    var preview: SharePreview<Image, Never> {
        SharePreview(Text(verbatim: card.title), image: Image(decorative: image, scale: ShareCard.scale))
    }

    func pngData() async throws -> Data { png }

    @MainActor
    static func render(_ card: ShareCard, in library: LibraryModel, notation: KeyNotation, locale: Locale) async -> ShareCardImage? {
        let layout = ShareCardLayout(card, notation: notation)
        // Only a set zooms out as far as it needs: a path (or chain) of any length keeps the 0.65x floor, so its
        // star names stay readable (the fresh review, 2026-12-01).
        let band = layout.band
        // The camera keeps the lit stars 24 pt from the band's top and bottom, room for a path's names. A set draws
        // no names, so it reserves none: its stars take the band's whole height (`CardCamera.namelessBand`).
        let nameless = CardCamera.namelessBand(MapRect(x: band.minX, y: band.minY, width: band.width, height: band.height))
        let framed = card.isPath
            ? band : CGRect(x: nameless.minX, y: nameless.minY, width: nameless.width, height: nameless.height)
        var link: URL?
        // The link's places and aspect are on the band the stars were framed into, so a set's top and bottom stars sit
        // 24 pt in from its ends, as every link's do, not on them (`CardCamera.linkPlace`).
        let linkBand = MapRect(x: framed.minX, y: framed.minY, width: framed.width, height: framed.height)
        let rendered = await CardRenderer.render(
            songIDs: card.songIDs, band: framed, showNames: card.isPath, zoomsOutFreely: !card.isPath,
            in: library, locale: locale, flag: "StarhopShareCard",
            onPlaced: { model, skyScale in
                // Each star's place on that band, 0 to 1, for the link: the sky drawn at the render's scale.
                let places = card.songIDs.map { id -> MapPoint? in
                    model.screenPoint(of: id).flatMap {
                        CardCamera.linkPlace(MapPoint(x: $0.x * skyScale, y: $0.y * skyScale), in: linkBand)
                    }
                }
                link = card.link(
                    places: Array(places.prefix(SharedLink.songLimit)), aspect: linkBand.height / linkBand.width, in: library
                )
            }
        ) { model, skyScale in
            ShareCardView(card: card, layout: layout, model: model, notation: notation, skyScale: skyScale)
        }
        guard let rendered else { return nil }
        return ShareCardImage(card: card, image: rendered.image, png: rendered.png, link: link ?? card.link(in: library))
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
