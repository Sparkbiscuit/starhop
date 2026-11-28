import SwiftUI
import TipKit

/// The app's one tip (docs/design/usability-1.md, 6): what the Star Map means, which no button can say.
/// No tour and no tips on buttons: if a button needs a tip, the button is wrong. Shown the first time the
/// sky has at least three stars, anchored to the view control; dismissed by its ✕ or by tapping any star
/// (`StarMapTip.starTapped`), and never again.
struct StarMapTip: Tip {
    /// The sky has had three stars or more on screen at least once.
    @Parameter static var hasThreeStars: Bool = false
    /// Tapping a star counts as reading the tip.
    static let starTapped = Tips.Event(id: "starMap.starTapped")
    /// Onboarding owes the plans screen (App/Onboarding/OnboardingHost.swift): the tip waits until it has
    /// come and gone, so a popover is never up when the sheet presents.
    @Parameter static var waitsForPlans: Bool = false

    var title: Text { Text(.tipStarsTitle) }
    /// The Mac says Click (docs/copy/m3-copy-pass.md).
    var message: Text? {
        #if os(macOS)
        Text(.tipStarsMessageClick)
        #else
        Text(.tipStarsMessage)
        #endif
    }
    var image: Image? { Image.symbol(Image.hopSymbolName) }

    var rules: [Rule] {
        #Rule(Self.$hasThreeStars) { $0 == true }
        #Rule(Self.$waitsForPlans) { $0 == false }
        #Rule(Self.starTapped) { $0.donations.count == 0 }
    }

    var options: [any TipOption] { [Tips.MaxDisplayCount(1)] }
}

enum StarhopTips {
    /// Once at launch. UI tests and screenshots pass `-StarhopNoTips YES` so the tip never covers what
    /// they look at.
    static func configure() {
        #if DEBUG
        if DebugFlags.bool("StarhopNoTips") { Tips.hideAllTipsForTesting() }
        if DebugFlags.bool("StarhopShowTips") { Tips.showAllTipsForTesting() }
        #endif
        try? Tips.configure([.displayFrequency(.immediate)])
    }
}
