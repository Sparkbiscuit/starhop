import Foundation
import Testing
@testable import StarhopCore

/// What StoreKit's current entitlements come to (`ProEntitlement.read`, which `ProStore` asks). StoreKit lists a
/// subscription that's active or in its billing grace period, and leaves out one in billing retry, expired or
/// refunded; these check that Starhop takes its list as it is.
@Suite("Starhop Pro's entitlement, from StoreKit's current entitlements")
struct ProEntitlementTests {
    private static let now = Date(timeIntervalSince1970: 1_764_288_000)
    private static let group = "22635809"

    private static func entry(
        _ productID: String, verified: Bool = true, revoked: Bool = false, upgraded: Bool = false,
        familyShared: Bool = false, expires: TimeInterval? = 86_400
    ) -> ProEntitlement.Entry {
        let isSubscription = productID != ProEntitlement.lifetimeID
        return ProEntitlement.Entry(
            productID: productID, isVerified: verified, revocationDate: revoked ? now : nil, isUpgraded: upgraded,
            isFamilyShared: familyShared, subscriptionGroupID: isSubscription ? group : nil,
            expirationDate: isSubscription ? expires.map { now.addingTimeInterval($0) } : nil
        )
    }

    @Test("The product IDs are App Store Connect's")
    func ids() {
        #expect(ProEntitlement.monthlyID == "com.christoforakis.starhop.pro.monthly")
        #expect(ProEntitlement.yearlyID == "com.christoforakis.starhop.pro.yearly")
        #expect(ProEntitlement.lifetimeID == "com.christoforakis.starhop.pro.lifetime")
    }

    @Test("Nothing listed is no Pro")
    func nothing() {
        let reading = ProEntitlement.read([])
        #expect(reading.plan == nil)
        #expect(!reading.ownsLifetime)
        #expect(reading.renewingGroupID == nil)
    }

    @Test("An active subscription is Pro on its plan")
    func active() {
        #expect(ProEntitlement.read([Self.entry(ProEntitlement.yearlyID)]).plan == .yearly)
        #expect(ProEntitlement.read([Self.entry(ProEntitlement.monthlyID)]).plan == .monthly)
    }

    @Test("Billing grace: StoreKit still lists it past its expiration date, and it's still Pro")
    func billingGrace() {
        // Sixteen days of grace (App Store Connect, production): the renewal failed and the period has ended,
        // but StoreKit keeps it in the current entitlements until the grace runs out. Starhop mustn't second
        // guess it with the expiration date.
        let inGrace = Self.entry(ProEntitlement.yearlyID, expires: -5 * 86_400)
        #expect(ProEntitlement.read([inGrace]).plan == .yearly)
        let monthlyInGrace = Self.entry(ProEntitlement.monthlyID, familyShared: true, expires: -1)
        #expect(ProEntitlement.read([monthlyInGrace]).plan == .monthly, "a family-shared one in grace too")
    }

    @Test("Billing retry past the grace: StoreKit leaves it out, so it lapses")
    func billingRetry() {
        // In billing retry, StoreKit drops the subscription from the current entitlements; all that's left is
        // anything else he owns.
        #expect(ProEntitlement.read([]).plan == nil)
        #expect(ProEntitlement.read([Self.entry(ProEntitlement.lifetimeID)]).plan == .lifetime, "unless he owns Lifetime")
    }

    @Test("A refunded or revoked transaction never counts")
    func revoked() {
        #expect(ProEntitlement.read([Self.entry(ProEntitlement.yearlyID, revoked: true)]).plan == nil)
        let refundedLifetime = ProEntitlement.read([Self.entry(ProEntitlement.lifetimeID, revoked: true)])
        #expect(refundedLifetime.plan == nil)
        #expect(!refundedLifetime.ownsLifetime)
    }

    @Test("A transaction that failed verification never counts")
    func unverified() {
        #expect(ProEntitlement.read([Self.entry(ProEntitlement.lifetimeID, verified: false)]).plan == nil)
        #expect(ProEntitlement.read([Self.entry(ProEntitlement.yearlyID, verified: false)]).plan == nil)
    }

    @Test("An upgraded subscription gives way to the one that replaced it")
    func upgraded() {
        let entries = [Self.entry(ProEntitlement.monthlyID, upgraded: true), Self.entry(ProEntitlement.yearlyID)]
        #expect(ProEntitlement.read(entries).plan == .yearly)
        #expect(ProEntitlement.read([Self.entry(ProEntitlement.monthlyID, upgraded: true)]).plan == nil)
    }

    @Test("Yearly wins over monthly, in either order")
    func yearlyFirst() {
        let monthly = Self.entry(ProEntitlement.monthlyID), yearly = Self.entry(ProEntitlement.yearlyID)
        #expect(ProEntitlement.read([monthly, yearly]).plan == .yearly)
        #expect(ProEntitlement.read([yearly, monthly]).plan == .yearly)
    }

    @Test("Lifetime wins over any subscription, and a lapsed one doesn't take it away")
    func lifetime() {
        let reading = ProEntitlement.read([Self.entry(ProEntitlement.yearlyID), Self.entry(ProEntitlement.lifetimeID)])
        #expect(reading.plan == .lifetime)
        #expect(reading.ownsLifetime)
        #expect(reading.renewingGroupID == Self.group, "his own yearly still renews: tell him how to cancel it")
        #expect(ProEntitlement.read([Self.entry(ProEntitlement.lifetimeID)]).plan == .lifetime)
    }

    @Test("Family Sharing counts, but a shared subscription isn't one he pays for")
    func familySharing() {
        let shared = ProEntitlement.read([Self.entry(ProEntitlement.yearlyID, familyShared: true)])
        #expect(shared.plan == .yearly)
        #expect(shared.renewingGroupID == nil)
        #expect(ProEntitlement.read([Self.entry(ProEntitlement.lifetimeID, familyShared: true)]).plan == .lifetime)
    }

    @Test("Another app's product, or one Starhop doesn't sell, is ignored")
    func otherProducts() {
        #expect(ProEntitlement.read([Self.entry("com.christoforakis.starhop.tip")]).plan == nil)
    }

    @Test("The period end is the plan's own subscription's, and Lifetime has none")
    func periodEnd() {
        let monthly = Self.entry(ProEntitlement.monthlyID, expires: 3 * 86_400)
        let yearly = Self.entry(ProEntitlement.yearlyID, expires: 200 * 86_400)
        #expect(ProEntitlement.read([monthly]).periodEnd == Self.now.addingTimeInterval(3 * 86_400))
        #expect(ProEntitlement.read([monthly, yearly]).periodEnd == Self.now.addingTimeInterval(200 * 86_400), "yearly's, as it's the plan")
        #expect(ProEntitlement.read([yearly, monthly]).periodEnd == Self.now.addingTimeInterval(200 * 86_400), "in either order")
        let upgraded = Self.entry(ProEntitlement.monthlyID, upgraded: true, expires: 9 * 86_400)
        #expect(ProEntitlement.read([upgraded]).periodEnd == nil, "an upgraded-away subscription isn't the plan")
        #expect(ProEntitlement.read([yearly, Self.entry(ProEntitlement.lifetimeID)]).periodEnd == nil, "Lifetime is for life")
        #expect(ProEntitlement.read([]).periodEnd == nil)
    }

    @Test("When Pro ended: the latest expiry or refund, never an unverified one")
    func lastEnd() {
        let early = Self.entry(ProEntitlement.monthlyID, expires: -40 * 86_400)
        let late = Self.entry(ProEntitlement.monthlyID, expires: -9 * 86_400)
        #expect(ProEntitlement.lastEnd([early, late]) == Self.now.addingTimeInterval(-9 * 86_400))
        // A refund ends it on the refund's date (`now` in these entries), even before the period would have.
        let refunded = Self.entry(ProEntitlement.yearlyID, revoked: true, expires: 300 * 86_400)
        #expect(ProEntitlement.lastEnd([early, refunded]) == Self.now)
        #expect(ProEntitlement.lastEnd([Self.entry(ProEntitlement.lifetimeID, revoked: true)]) == Self.now, "a refunded Lifetime")
        let forged = Self.entry(ProEntitlement.yearlyID, verified: false, expires: -1 * 86_400)
        #expect(ProEntitlement.lastEnd([early, forged]) == Self.now.addingTimeInterval(-40 * 86_400))
        #expect(ProEntitlement.lastEnd([Self.entry("com.christoforakis.starhop.tip", expires: -1)]) == nil)
        #expect(ProEntitlement.lastEnd([]) == nil)
    }
}
