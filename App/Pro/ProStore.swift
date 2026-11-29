import Foundation
import Observation
import os
import StarhopCore
import StoreKit
import SwiftUI

/// Starhop Pro (docs/spec/monetization.md): the products, the entitlement, buying, restoring and offer codes.
/// One for the app, made at launch so `Transaction.updates` is heard from the first moment (a purchase
/// finished on another device, Ask to Buy approved, a renewal, a refund), and in every window's environment.
///
/// - **Pro** is an active or grace-period subscription in the Starhop Pro group, or the lifetime purchase,
///   read from `Transaction.currentEntitlements`. StoreKit keeps those on the device, so it works offline.
///   Family-shared transactions count.
/// - **Lapsed** is no Pro now after having had it on this Apple Account: a subscription that ended or was
///   refunded, or a refunded lifetime. Nothing is locked when Pro lapses: the free plan's limits apply again
///   (`PlanAllowance`), and iCloud sync pauses (`SyncModel`).
/// - **Gates never live here.** Each screen asks at its entry point (`AppModel.allows(_:)`), so imports, sync
///   from another device and undo always pass.
///
/// Debug builds: `-StarhopPro free|pro|lifetime|lapsed` forces a state for UI tests and shots, and StoreKit
/// isn't asked (`-StarhopProDate 2026-12-12` gives a forced subscription its renewal date, or a lapse its end);
/// a sync soak launch (`-StarhopSoak`) is Pro, so the soak's devices sync (App/Debug/DebugLaunch.swift
/// lists both). A Debug run from Xcode buys from App/Supporting/Starhop.storekit (project.yml).
@Observable @MainActor
final class ProStore {
    /// Monthly, yearly or lifetime (StarhopCore, where the entitlement's rules are tested).
    typealias Plan = ProEntitlement.Plan

    enum Status: Sendable, Hashable {
        /// Never had Pro on this Apple Account.
        case free
        case pro(Plan)
        /// Had Pro, and doesn't now.
        case lapsed

        var isPro: Bool {
            if case .pro = self { true } else { false }
        }

        var plan: Plan? {
            if case let .pro(plan) = self { plan } else { nil }
        }
    }

    /// When Pro's subscription period ends, and whether it renews then: About's "renews Dec 12".
    struct Renewal: Sendable, Hashable {
        let date: Date
        /// False once the person has turned renewal off: Pro ends on `date`.
        let willRenew: Bool
    }

    /// What a purchase came to.
    enum PurchaseOutcome: Sendable, Hashable {
        /// Bought, verified and finished: Pro now.
        case purchased
        /// Waiting on Ask to Buy or a payment problem; `Transaction.updates` brings it when it's settled.
        case pending
        case cancelled
    }

    // MARK: - Products (App Store Connect's IDs; App/Supporting/Starhop.storekit has the same)

    static let monthlyID = ProEntitlement.monthlyID
    static let yearlyID = ProEntitlement.yearlyID
    static let lifetimeID = ProEntitlement.lifetimeID
    /// The Starhop Pro subscription group, as App Store Connect numbered it. App/Supporting/Starhop.storekit
    /// gives its group the same ID, so `SubscriptionStoreView(groupID:)` works in a Debug run from Xcode too.
    /// Yearly ranks above monthly in it.
    static let groupID = "22635809"
    /// The group's subscriptions, yearly first: the one the plans screen leads with.
    static let subscriptionIDs = [yearlyID, monthlyID]
    static let productIDs = subscriptionIDs + [lifetimeID]

    /// Where to manage a subscription on the Mac, where macOS 26 has no `manageSubscriptionsSheet`.
    static let manageSubscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")!
    /// The plans screen's policy links (App Review 3.1.2), on Starhop's public site.
    static let termsURL = URL(string: "https://christoforakis.com/starhop/terms/")!
    static let privacyURL = URL(string: "https://christoforakis.com/starhop/privacy/")!

    // MARK: - State

    private(set) var status: Status
    /// The products, in `productIDs` order; empty until they load or if they couldn't.
    private(set) var products: [Product] = []
    /// The products didn't load: no network, or a build whose products App Store Connect doesn't have yet.
    private(set) var productsFailed = false
    /// The lifetime purchase is owned while a subscription this Apple Account pays for still renews: tell
    /// the person how to cancel it (`manageSubscriptionsSheet` on iOS, `manageSubscriptionsURL` on the Mac).
    private(set) var hasRedundantSubscription = false
    /// A purchase or restore is under way.
    private(set) var isBusy = false
    /// When Pro's subscription renews or ends, as StoreKit's renewal info says. Nil on Lifetime, with no Pro,
    /// in billing grace past the date, or when StoreKit couldn't say (About then names the plan alone).
    private(set) var renewal: Renewal?
    /// When Pro ended, while lapsed (`ProEntitlement.lastEnd`); nil when no transaction says.
    private(set) var endedAt: Date?

    var isPro: Bool { status.isPro }

    var monthly: Product? { product(Self.monthlyID) }
    var yearly: Product? { product(Self.yearlyID) }
    var lifetime: Product? { product(Self.lifetimeID) }

    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var firstCheck: Task<Void, Never>?
    /// The newest look at the entitlements, which the next one waits for (`refresh()`).
    @ObservationIgnored private var lastLook: Task<Void, Never>?
    @ObservationIgnored private var loading: Task<Void, Never>?
    /// The debug flag's state, when one is forced: StoreKit isn't asked then.
    @ObservationIgnored private let forced: Status?
    @ObservationIgnored private let defaults: UserDefaults

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "pro")
    /// The last status seen, so a gate asked in the first moments of a launch, before StoreKit answers, reads
    /// what the last launch knew. StoreKit's answer replaces it at once.
    static let lastStatusKey = "pro.lastStatus"
    /// Set once Pro has been seen on this device, so a subscription that ends reads as lapsed even if its
    /// transactions are gone (Family Sharing turned off).
    static let hadProKey = "pro.hadPro"

    init(defaults: UserDefaults = .standard, forced: Status? = ProStore.debugStatus()) {
        self.defaults = defaults
        self.forced = forced
        status = forced ?? Self.rememberedStatus(defaults: defaults)
        if let forced {
            (renewal, endedAt) = Self.debugDates(for: forced)
            return
        }
        // Transactions that arrive outside a purchase call: Ask to Buy approved, a renewal, a refund, a purchase
        // on another device, and any left unfinished when the app last quit (StoreKit sends those first).
        listener = Task { [weak self] in
            for await update in Transaction.updates {
                if case let .verified(transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
        firstCheck = Task { [weak self] in await self?.refresh() }
    }

    /// What a launch knows before StoreKit answers: the debug flag's state, else the last status seen, else
    /// free. iCloud sync decides from it at startup too, and again once StoreKit answers.
    static func rememberedStatus(defaults: UserDefaults = .standard) -> Status {
        debugStatus() ?? defaults.string(forKey: lastStatusKey).flatMap(Status.init(storageValue:)) ?? .free
    }

    /// Waits for the first look at the entitlements, so a decision that mustn't guess (starting iCloud sync)
    /// starts from StoreKit's answer, not the remembered one.
    func ready() async {
        await firstCheck?.value
    }

    // MARK: - The entitlement

    /// Reads the entitlements again: at launch, after every update, purchase and restore, and when the app
    /// comes to the front (a subscription can end while it's away, with no update).
    ///
    /// One look at a time, in the order asked: each starts once the one before has finished. Two at once could
    /// land out of order. Coming back to the front as Ask to Buy is approved, say, starts a look before StoreKit
    /// has the approval and another after it; the first, slowed by its pass over `Transaction.all`, could
    /// finish last and take Pro away again (and pause sync) until the app next came to the front.
    func refresh() async {
        if let forced {
            status = forced
            return
        }
        let previous = lastLook
        let look = Task { [weak self] in
            await previous?.value
            await self?.readEntitlements()
        }
        lastLook = look
        await look.value
    }

    /// One look at the entitlements (`refresh()` runs them one at a time).
    private func readEntitlements() async {
        // StoreKit lists the lifetime purchase and each subscription that's active or in its billing grace
        // period, family-shared ones too, and leaves out one in billing retry. `ProEntitlement` takes the list
        // as it is, and never trusts one that failed verification (StarhopCore, ProEntitlementTests).
        var entries: [ProEntitlement.Entry] = []
        for await result in Transaction.currentEntitlements {
            let isVerified = if case .verified = result { true } else { false }
            let transaction = result.unsafePayloadValue
            entries.append(ProEntitlement.Entry(
                productID: transaction.productID, isVerified: isVerified, revocationDate: transaction.revocationDate,
                isUpgraded: transaction.isUpgraded, isFamilyShared: transaction.ownershipType != .purchased,
                subscriptionGroupID: transaction.subscriptionGroupID, expirationDate: transaction.expirationDate
            ))
        }
        let reading = ProEntitlement.read(entries)
        let ownsLifetime = reading.ownsLifetime, renewingGroup = reading.renewingGroupID
        let next: Status
        if let plan = reading.plan {
            next = .pro(plan)
            defaults.set(true, forKey: Self.hadProKey)
        } else {
            next = await hadPro() ? .lapsed : .free
        }
        // What About says beside the plan: the renewal, or when Pro ended. Read before the status changes, so
        // the line never shows the new plan with the old one's date.
        let nextRenewal: Renewal? = switch next {
        case .pro(.monthly): await renewal(of: Self.monthlyID, periodEnd: reading.periodEnd)
        case .pro(.yearly): await renewal(of: Self.yearlyID, periodEnd: reading.periodEnd)
        default: nil
        }
        let nextEnd = next == .lapsed ? await lastEnd() : nil
        if nextRenewal != renewal { renewal = nextRenewal }
        if nextEnd != endedAt { endedAt = nextEnd }
        if next != status { status = next }
        defaults.set(next.storageValue, forKey: Self.lastStatusKey)
        let redundant: Bool
        if ownsLifetime, let renewingGroup {
            redundant = await ownSubscriptionRenews(inGroup: renewingGroup)
        } else {
            redundant = false
        }
        if redundant != hasRedundantSubscription { hasRedundantSubscription = redundant }
    }

    /// Pro was seen here before, or this Apple Account has a Starhop Pro transaction that's no longer an
    /// entitlement (an ended subscription, a refund).
    private func hadPro() async -> Bool {
        if defaults.bool(forKey: Self.hadProKey) { return true }
        let ids = Set(Self.productIDs)
        for await result in Transaction.all {
            if case let .verified(transaction) = result, ids.contains(transaction.productID) { return true }
        }
        return false
    }

    /// When the subscription `productID` (the plan's) renews or ends, from StoreKit's renewal info. Nil when
    /// StoreKit has no status for it, or the date has passed (billing grace, where "renews" would be wrong).
    private func renewal(of productID: String, periodEnd: Date?) async -> Renewal? {
        guard let statuses = try? await Product.SubscriptionInfo.status(for: Self.groupID) else { return nil }
        for status in statuses {
            guard case let .verified(transaction) = status.transaction, transaction.productID == productID,
                  case let .verified(info) = status.renewalInfo, status.state == .subscribed,
                  let date = info.renewalDate ?? transaction.expirationDate ?? periodEnd, date > .now
            else { continue }
            return Renewal(date: date, willRenew: info.willAutoRenew)
        }
        return nil
    }

    /// The latest a Starhop Pro transaction ran to: when a lapsed Pro ended.
    private func lastEnd() async -> Date? {
        var entries: [ProEntitlement.Entry] = []
        for await result in Transaction.all {
            let isVerified = if case .verified = result { true } else { false }
            let transaction = result.unsafePayloadValue
            entries.append(ProEntitlement.Entry(
                productID: transaction.productID, isVerified: isVerified, revocationDate: transaction.revocationDate,
                expirationDate: transaction.expirationDate
            ))
        }
        return ProEntitlement.lastEnd(entries)
    }

    /// A subscription in `groupID` that this Apple Account pays for (not one shared by family) will renew.
    private func ownSubscriptionRenews(inGroup groupID: String) async -> Bool {
        guard let statuses = try? await Product.SubscriptionInfo.status(for: groupID) else { return false }
        return statuses.contains { status in
            guard case let .verified(renewal) = status.renewalInfo, case let .verified(transaction) = status.transaction else {
                return false
            }
            return transaction.ownershipType == .purchased && renewal.willAutoRenew && status.state != .expired
                && status.state != .revoked
        }
    }

    // MARK: - Products

    /// Loads the products once (again after a failure). The plans sheet calls it as it opens.
    func loadProducts() async {
        if !products.isEmpty { return }
        if let loading { return await loading.value }
        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let loaded = try await Product.products(for: Self.productIDs)
                products = Self.productIDs.compactMap { id in loaded.first { $0.id == id } }
                productsFailed = products.isEmpty
            } catch {
                Self.log.error("Couldn't load the products: \(String(describing: error), privacy: .public)")
                productsFailed = true
            }
        }
        loading = task
        await task.value
        loading = nil
    }

    private func product(_ id: String) -> Product? {
        products.first { $0.id == id }
    }

    // MARK: - Buying and restoring

    /// Buys `product` (the lifetime button; `SubscriptionStoreView` buys subscriptions itself and hands its
    /// result to `handle(_:)`). With SwiftUI's `purchase` action from the environment, StoreKit shows its
    /// sheet over the right window; without one, over the active window.
    @discardableResult
    func purchase(_ product: Product, using action: PurchaseAction? = nil) async throws -> PurchaseOutcome {
        isBusy = true
        defer { isBusy = false }
        let result: Product.PurchaseResult
        if let action {
            result = try await action(product)
        } else {
            result = try await product.purchase()
        }
        return try await handle(result)
    }

    /// Settles a purchase's result: a verified transaction is finished and Pro read again. A transaction
    /// that fails verification is never trusted, and throws.
    @discardableResult
    func handle(_ result: Product.PurchaseResult) async throws -> PurchaseOutcome {
        switch result {
        case let .success(verification):
            switch verification {
            case let .verified(transaction):
                await transaction.finish()
                await refresh()
                return .purchased
            case let .unverified(_, error):
                Self.log.error("A purchase failed verification: \(String(describing: error), privacy: .public)")
                throw error
            }
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    /// Restore Purchases: asks the App Store for this Apple Account's transactions (it may ask the person to
    /// sign in), then reads Pro again.
    func restore() async throws {
        isBusy = true
        defer { isBusy = false }
        try await AppStore.sync()
        await refresh()
    }

    // MARK: - Debug

    /// `-StarhopPro free|pro|lifetime|lapsed` (Debug builds), or Pro for a sync soak launch. Nil: ask StoreKit.
    nonisolated static func debugStatus() -> Status? {
        #if DEBUG
        switch DebugFlags.string("StarhopPro")?.lowercased() {
        case "free": return .free
        case "pro": return .pro(.yearly)
        case "lifetime": return .pro(.lifetime)
        case "lapsed": return .lapsed
        default: return DebugFlags.string("StarhopSoak") != nil ? .pro(.yearly) : nil
        }
        #else
        return nil
        #endif
    }

    /// A forced state's dates, from `-StarhopProDate yyyy-MM-dd` (Debug builds): a subscription renews then, and
    /// a lapse ended then. Nothing without the flag, as StoreKit gives nothing for a forced state.
    private static func debugDates(for status: Status) -> (Renewal?, Date?) {
        #if DEBUG
        // Noon on that day where the device is, so no time zone moves it to the day before.
        let parts = (DebugFlags.string("StarhopProDate") ?? "").split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3,
              let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
        else { return (nil, nil) }
        switch status {
        case .pro(.monthly), .pro(.yearly): return (Renewal(date: date, willRenew: true), nil)
        case .lapsed: return (nil, date)
        case .free, .pro(.lifetime): return (nil, nil)
        }
        #else
        return (nil, nil)
        #endif
    }
}

extension ProStore.Status {
    /// How the last status is remembered between launches.
    var storageValue: String {
        switch self {
        case .free: "free"
        case let .pro(plan): "pro." + plan.rawValue
        case .lapsed: "lapsed"
        }
    }

    init?(storageValue: String) {
        switch storageValue {
        case "free": self = .free
        case "lapsed": self = .lapsed
        default:
            guard storageValue.hasPrefix("pro."), let plan = ProStore.Plan(rawValue: String(storageValue.dropFirst(4))) else { return nil }
            self = .pro(plan)
        }
    }
}
