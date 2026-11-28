import SwiftUI

/// ====================================================================================================
/// THE SPOT FOR THE PURCHASE ROWS (branch m3-storekit fills this in; m3-presubmit leaves it empty)
/// ====================================================================================================
///
/// About Starhop (`AboutView`) shows this view between the three page links and the Acknowledgements row. The
/// StoreKit work replaces `body` with one grouped `Section` holding the rows App Review asks for:
/// - Restore Purchases,
/// - Redeem Code (the offer-code sheet),
/// - Manage Subscription.
///
/// Give each row an accessibility identifier ("about.restorePurchases", "about.redeemCode",
/// "about.manageSubscription"), use `.aboutRowSurface()` on the Section as `AboutView`'s other sections do, and hold the
/// rating prompt while a purchase is in flight (`.holdsReviewPrompt(.purchase)`, App/Model/ReviewPrompt.swift).
/// The same view serves iPhone, iPad and the Mac's About tab.
struct AboutPurchaseRows: View {
    var body: some View {
        EmptyView()
    }
}
