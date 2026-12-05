import Foundation
import SwiftUI

/// Give a Friend Two Weeks of Pro (docs/design/gift-pro.md): Apple's offer code on Starhop Pro Monthly, two
/// weeks free and then $7.99 a month, redeemed on Apple's own sheet, which shows the price and terms before
/// anyone confirms. The code, its redeem link and its end date live here and nowhere else.
///
/// It's offered quietly, for everyone, free or Pro: a row in About under the plan line (`AboutView`, and a line
/// under the plan in the Mac's About panel, `AboutPanel`), and Give a Friend Two Weeks of Pro… in the Mac's
/// Starhop menu, after About Starhop (`StarhopCommands`). Never on the plans sheet or a share card's menu, and
/// never a prompt, banner or badge. Once the end date passes, every one of them goes: nothing in the app ever
/// shows a code that no longer works.
enum GiftOffer {
    /// The offer code in App Store Connect ("DJ friend gift", docs/spec/monetization.md).
    static let code = "DJFRIEND"

    /// Apple's redeem page for the code, on Starhop's App Store ID: it opens the App Store's offer sheet with
    /// the code filled in.
    static let link = URL(string: "https://apps.apple.com/redeem?ctx=offercodes&id=6835251078&code=\(code)")!

    /// When the offer ends, as App Store Connect has it; nil while it has no end date (DJFRIEND has none). Set
    /// it here the day the offer gets one, and the row and the menu item go once it passes.
    static let endDate: Date? = nil

    /// Whether the offer still works, so it's offered: always while it has no end date. In Debug builds
    /// `-StarhopGiftEnded YES` acts as if today were past the end date, so the app without it can be seen.
    static func isAvailable(now: Date = .now) -> Bool {
        #if DEBUG
        if DebugFlags.bool("StarhopGiftEnded") { return false }
        #endif
        guard let endDate else { return true }
        return now < endDate
    }
}

/// The system's share sheet with the offer: the words and the redeem link after them, and no picture (an image
/// of an offer is an ad, and the link is what the friend needs). Its preview is "Two Weeks of Starhop Pro" beside
/// the app's icon. About's row and the Mac's menu item each give it their own label.
struct GiftShareLink<Label: View>: View {
    @ViewBuilder var label: Label

    var body: some View {
        ShareLink(
            item: GiftOffer.link,
            message: Text(.giftMessage),
            preview: SharePreview(Text(.giftPreview), icon: Image(.aboutIcon))
        ) {
            label
        }
    }
}
