import Foundation

/// Starhop Pro's entitlement (docs/spec/monetization.md, Entitlement): what StoreKit's current entitlements
/// come to. The app (`ProStore`) reads `Transaction.currentEntitlements` into `Entry` values and asks here, so
/// the rules are tested without StoreKit.
///
/// **StoreKit's list is the truth.** It holds the lifetime purchase and each subscription that's active or in
/// its billing grace period, family-shared ones included, and leaves out one that's expired, refunded or in
/// billing retry past its grace. So a subscription in grace stays Pro even though its expiration date has
/// passed, and nothing here looks at that date: App Store Connect's grace period (16 days, every renewal)
/// promises subscribers Pro until it runs out.
public enum ProEntitlement {
    public enum Plan: String, Sendable, Hashable, CaseIterable {
        case monthly
        case yearly
        case lifetime
    }

    // MARK: - The products (App Store Connect's IDs; App/Supporting/Starhop.storekit has the same)

    public static let monthlyID = "com.christoforakis.starhop.pro.monthly"
    public static let yearlyID = "com.christoforakis.starhop.pro.yearly"
    public static let lifetimeID = "com.christoforakis.starhop.pro.lifetime"

    /// One transaction from StoreKit's current entitlements.
    public struct Entry: Sendable, Hashable {
        public var productID: String
        /// StoreKit verified it. One that failed verification is never trusted.
        public var isVerified: Bool
        public var revocationDate: Date?
        /// Replaced by a higher plan in the same group.
        public var isUpgraded: Bool
        /// Shared by a family member, rather than bought on this Apple Account.
        public var isFamilyShared: Bool
        public var subscriptionGroupID: String?
        /// When the period paid for ends. Never read: in billing grace it has passed and it's still Pro.
        public var expirationDate: Date?

        public init(
            productID: String, isVerified: Bool, revocationDate: Date? = nil, isUpgraded: Bool = false,
            isFamilyShared: Bool = false, subscriptionGroupID: String? = nil, expirationDate: Date? = nil
        ) {
            self.productID = productID
            self.isVerified = isVerified
            self.revocationDate = revocationDate
            self.isUpgraded = isUpgraded
            self.isFamilyShared = isFamilyShared
            self.subscriptionGroupID = subscriptionGroupID
            self.expirationDate = expirationDate
        }
    }

    /// What the entitlements come to.
    public struct Reading: Sendable, Hashable {
        /// Pro's plan: Lifetime over any subscription, yearly over monthly. Nil is no Pro now.
        public var plan: Plan?
        public var ownsLifetime: Bool
        /// The group of a subscription this Apple Account pays for (not one shared by family), for telling a
        /// Lifetime owner it still renews.
        public var renewingGroupID: String?
    }

    /// Reads StoreKit's current entitlements: verified, not revoked, and not upgraded away.
    public static func read(_ entries: some Sequence<Entry>) -> Reading {
        var subscription: Plan?
        var ownsLifetime = false
        var renewingGroupID: String?
        for entry in entries {
            guard entry.isVerified, entry.revocationDate == nil else { continue }
            switch entry.productID {
            case lifetimeID:
                ownsLifetime = true
            case yearlyID, monthlyID:
                guard !entry.isUpgraded else { continue }
                let plan: Plan = entry.productID == yearlyID ? .yearly : .monthly
                if subscription != .yearly { subscription = plan }
                if !entry.isFamilyShared { renewingGroupID = entry.subscriptionGroupID }
            default:
                continue
            }
        }
        return Reading(plan: ownsLifetime ? .lifetime : subscription, ownsLifetime: ownsLifetime, renewingGroupID: renewingGroupID)
    }
}
