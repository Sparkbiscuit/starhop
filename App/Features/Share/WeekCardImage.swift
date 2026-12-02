import StarhopCore
import SwiftUI

/// Draws the week card (week-card.md) on a sky of its own, as the share card's is drawn: the whole library framed
/// at Fit into the map band, every star and line at a quarter, the week's stars and transitions lit with the lane
/// at three times, and only the best new mix's two names.
@MainActor
enum WeekCardImage {
    static func render(_ card: WeekCard, in library: LibraryModel, locale: Locale) async -> RenderedCard? {
        let layout = WeekCardLayout(card, locale: locale)
        // Its two names only with its line: a best new mix too long for five lines leaves both out, as a week without
        // one does, and its two stars stay lit.
        let named = layout.best == nil ? [] : card.best.map { [$0.fromID, $0.toID] } ?? []
        return await CardRenderer.render(
            in: library, locale: locale, flag: "StarhopWeekCard",
            frame: { model in
                model.setStillWeek(
                    lit: card.litSongIDs, hops: card.hops.map { (from: $0.from, to: $0.to) }, named: named,
                    in: layout.band
                )
            }
        ) { model, skyScale in
            WeekCardView(card: card, layout: layout, model: model, skyScale: skyScale, locale: locale)
        }
    }
}

/// The week card from a menu (the Library's … menu, the Mac's File menu), where nothing renders ahead: the share
/// sheet opens at once with the title for its preview, and the card renders when a destination asks for the file.
/// Its week ends then, not when the menu was drawn, which may have been days before.
struct WeekCardFile: CardFile {
    let library: LibraryModel
    let locale: Locale

    var fileName: String { WeekCard.fileName(endingAt: .now, locale: locale) }
    var message: Text { WeekCard.message }
    var preview: SharePreview<Never, Never> { SharePreview(Text(.weekCardTitle)) }

    func pngData() async throws -> Data {
        guard let png = await Self.render(library: library, locale: locale) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return png
    }

    @MainActor
    private static func render(library: LibraryModel, locale: Locale) async -> Data? {
        guard let card = WeekCard.make(in: library, now: .now) else { return nil }
        return await WeekCardImage.render(card, in: library, locale: locale)?.png
    }
}

/// Share This Week (week-card.md, Where it's offered): the week card through the share sheet, a `ShareLink`, so on
/// the Mac's File menu it's a submenu with no ellipsis. Its menus show it only when `WeekCard.isOffered`: never
/// with nothing saved this week, never in the sample sky, and never as a prompt.
struct WeekShareLink: View {
    let library: LibraryModel

    var body: some View {
        let file = WeekCardFile(library: library, locale: .current)
        ShareLink(item: file, message: file.message, preview: file.preview) {
            Label {
                Text(.weekCardShare)
            } icon: {
                Image(systemName: "square.and.arrow.up")
            }
        }
        .accessibilityIdentifier("library.shareWeek")
    }
}
