import StarhopCore
import SwiftUI

/// The pair card rendered ahead, as the share card's image is: the transition page's Share opens the share
/// sheet with it at once.
struct PairCardImage: CardFile {
    let card: PairCard
    let image: CGImage
    let png: Data
    /// The pair's share link, its two stars where the render put them.
    let link: URL

    var fileName: String { card.fileName }
    var message: Text { card.message(link: link) }

    var preview: SharePreview<Image, Never> {
        SharePreview(Text(verbatim: card.title), image: Image(decorative: image, scale: ShareCard.scale))
    }

    func pngData() async throws -> Data { png }

    @MainActor
    static func render(_ card: PairCard, in library: LibraryModel, locale: Locale) async -> PairCardImage? {
        let layout = PairCardLayout(card)
        let band = layout.band
        var link: URL?
        // A path of two, both names on: a near pair stops at 1.2x in the band's middle, with its neighbours round it.
        let rendered = await CardRenderer.render(
            songIDs: card.songIDs, band: band, showNames: true, zoomsOutFreely: false,
            in: library, locale: locale, flag: "StarhopPairCard",
            onPlaced: { model, skyScale in
                let places = card.songIDs.map { id -> MapPoint? in
                    guard let point = model.screenPoint(of: id), band.width > 0, band.height > 0 else { return nil }
                    return MapPoint(
                        x: (point.x * skyScale - band.minX) / band.width, y: (point.y * skyScale - band.minY) / band.height
                    )
                }
                link = card.path.link(places: places, aspect: band.height / band.width, in: library)
            }
        ) { model, skyScale in
            PairCardView(card: card, layout: layout, model: model, skyScale: skyScale)
        }
        guard let rendered else { return nil }
        return PairCardImage(card: card, image: rendered.image, png: rendered.png, link: link ?? card.path.link(in: library))
    }
}

extension PairCard: RenderableCard {
    /// The card shows no key in the person's notation (the mix check's reasons are Camelot), so it ignores it.
    @MainActor
    static func render(_ card: PairCard, in library: LibraryModel, notation: KeyNotation, locale: Locale) async -> PairCardImage? {
        await PairCardImage.render(card, in: library, locale: locale)
    }
}

typealias PairCardRequest = CardRequest<PairCard>
typealias PreparedPairCard = PreparedCard<PairCard>

/// The pair card from a menu (a Try Next row's, the Mac's Transition menu), where nothing could render ahead:
/// the share sheet opens at once, with the question for its preview, and the card renders when a destination
/// asks for the file.
struct PairCardFile: CardFile {
    let card: PairCard
    let library: LibraryModel
    let locale: Locale

    var fileName: String { card.fileName }
    /// Nothing rendered yet, so the link lays its two stars out from the songs, as a set sheet's does
    /// (made where the menu builds the file, on the main actor).
    let link: URL

    @MainActor
    init(card: PairCard, library: LibraryModel, locale: Locale) {
        self.card = card
        self.library = library
        self.locale = locale
        link = card.path.link(in: library)
    }

    var message: Text { card.message(link: link) }
    var preview: SharePreview<Never, Never> { SharePreview(Text(verbatim: card.title)) }

    func pngData() async throws -> Data {
        guard let image = await PairCardImage.render(card, in: library, locale: locale) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return image.png
    }
}
