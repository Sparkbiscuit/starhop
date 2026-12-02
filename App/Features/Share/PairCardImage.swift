import StarhopCore
import SwiftUI

/// The pair card rendered ahead, as the share card's image is: the transition page's Share opens the share
/// sheet with it at once.
struct PairCardImage: CardFile {
    let card: PairCard
    let image: CGImage
    let png: Data

    var fileName: String { card.fileName }
    var message: Text { card.message }

    var preview: SharePreview<Image, Never> {
        SharePreview(Text(verbatim: card.title), image: Image(decorative: image, scale: ShareCard.scale))
    }

    func pngData() async throws -> Data { png }

    @MainActor
    static func render(_ card: PairCard, in library: LibraryModel, locale: Locale) async -> PairCardImage? {
        let layout = PairCardLayout(card)
        // A path of two, both names on: a near pair stops at 1.2x in the band's middle, with its neighbours round it.
        let rendered = await CardRenderer.render(
            songIDs: card.songIDs, band: layout.band, showNames: true, zoomsOutFreely: false,
            in: library, locale: locale, flag: "StarhopPairCard"
        ) { model, skyScale in
            PairCardView(card: card, layout: layout, model: model, skyScale: skyScale)
        }
        return rendered.map { PairCardImage(card: card, image: $0.image, png: $0.png) }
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
    var message: Text { card.message }
    var preview: SharePreview<Never, Never> { SharePreview(Text(verbatim: card.title)) }

    func pngData() async throws -> Data {
        guard let image = await PairCardImage.render(card, in: library, locale: locale) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return image.png
    }
}
