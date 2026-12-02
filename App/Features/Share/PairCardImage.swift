import StarhopCore
import SwiftUI

/// The pair card drawn: what `PairCardFile` hands a destination, and what `-StarhopPairCard` writes.
struct PairCardImage {
    let card: PairCard
    let image: CGImage
    let png: Data

    /// Draws the card on a sky of its own for the library, with the Debug flag `-StarhopPairCard`'s timing.
    @MainActor
    static func render(_ card: PairCard, in library: LibraryModel, locale: Locale) async -> PairCardImage? {
        let layout = PairCardLayout(card)
        // A path of two, both names on: a near pair stops at 1.2x in the band's middle, with its neighbours round it;
        // a far pair zooms out as far as it takes to keep both stars and both names in the band, and the names keep
        // their 1x size (pair-card.md, The map band). Both stars always carry their names, in as many lines as they
        // take (pair-card.md, When a name won't fit).
        let rendered = await CardRenderer.render(
            songIDs: card.songIDs, band: layout.band, showNames: true, zoomsOutFreely: true, namesKeepSize: true,
            nameLineLimit: nil, in: library, locale: locale, flag: "StarhopPairCard"
        ) { model, skyScale in
            PairCardView(card: card, layout: layout, model: model, skyScale: skyScale)
        }
        guard let rendered else { return nil }
        return PairCardImage(card: card, image: rendered.image, png: rendered.png)
    }
}

/// The pair card from the transition page's Share, a Try Next row's menu and the Mac's Transition menu: the share
/// sheet opens at once, with the question for its preview, and the card renders when a destination asks for the
/// file, so nothing draws a sky until someone shares.
struct PairCardFile: CardFile {
    let card: PairCard
    let library: LibraryModel
    let locale: Locale

    var fileName: String { card.fileName }
    /// Nothing rendered yet, so the link lays its two stars out from the songs, as a set sheet's does
    /// (made where the page or menu builds the file, on the main actor).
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
