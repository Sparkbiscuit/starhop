import StarhopCore
import StoreKit
import SwiftUI

/// The plans sheet, as a plain placeholder: track A2 builds docs/design/plans-screen.md in its place. It's
/// Apple's `SubscriptionStoreView` for the Starhop Pro group, so the 3.1.2 list is met as it stands (each
/// plan's name, length and billed price, the trial and the price after it, Restore, Redeem Code, the Terms of
/// Use and Privacy Policy, a close), with the design's headline and line for the reason, its rows and its
/// reassurance above, and Lifetime as StoreKit's own `ProductView`.
///
/// Its words never name Apple Music, Spotify or SoundCloud. Anything that shows it goes through
/// `presentPlans` (App/Pro/PlansPresentation.swift), which also runs a stopped action's `onPro` once it
/// closes with Pro on; this view only takes the reason.
struct PlansSheet: View {
    let reason: PlansReason

    @Environment(ProStore.self) private var pro
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            SubscriptionStoreView(groupID: ProStore.groupID) {
                marketing
            }
            .storeButton(.visible, for: .restorePurchases, .redeemCode, .policies)
            // The close is ours, in the toolbar.
            .storeButton(.hidden, for: .cancellation)
            .subscriptionStorePolicyDestination(url: ProStore.termsURL, for: .termsOfService)
            .subscriptionStorePolicyDestination(url: ProStore.privacyURL, for: .privacyPolicy)
            // The subscriptions and Lifetime both: verified, finished, and Pro read again.
            .onInAppPurchaseCompletion { _, result in
                if case let .success(outcome) = result { _ = try? await pro.handle(outcome) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    #if os(macOS)
                    Button {
                        dismiss()
                    } label: {
                        Text(.plansNotNow)
                    }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("plans.close")
                    #else
                    Button(role: .close) {
                        dismiss()
                    }
                    .accessibilityIdentifier("plans.close")
                    #endif
                }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        // Bought, restored or redeemed: it closes, and what was stopped carries on (`PlansSlot`). A lifetime
        // owner whose subscription still renews is told by `PlansHost` once it's closed.
        .onChange(of: pro.status) { old, new in
            if new.isPro, new != old { dismiss() }
        }
        .preferredColorScheme(.dark)
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 540, minHeight: 640, idealHeight: 760)
        #endif
    }

    // MARK: - Above the plans

    private var marketing: some View {
        VStack(spacing: 16) {
            VStack(spacing: 8) {
                Text(headline)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("plans.title")
                Text(line)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("plans.lead")
            }
            .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Self.rows, id: \.glyph) { row in
                    Label {
                        Text(row.words)
                    } icon: {
                        Image(systemName: row.glyph)
                            .foregroundStyle(Color.starGold)
                    }
                }
            }
            .frame(maxWidth: 360, alignment: .leading)
            Text(.plansReassurance)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if pro.status.plan == .lifetime {
                Text(.plansLifetimeOwned)
                    .font(.headline)
            } else {
                ProductView(id: ProStore.lifetimeID)
                    .productViewStyle(.compact)
                    .accessibilityIdentifier("plans.lifetime")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 20)
        .frame(maxWidth: 520)
    }

    /// What Pro adds, with the glyphs those features use in the app.
    private static let rows: [(glyph: String, words: LocalizedStringResource)] = [
        ("infinity", .plansRowUnlimited),
        ("point.topleft.down.to.point.bottomright.curvepath", .plansRowPaths),
        ("headphones", .plansRowBooth),
        ("square.and.arrow.up", .plansRowExports),
        ("icloud", .plansRowSync),
    ]

    private var headline: LocalizedStringResource {
        switch reason {
        case .onboarding, .upgrade: .plansHeadlineOnboarding
        case .transitionLimit: .plansHeadlineTransitionLimit
        case .setLimit: .plansHeadlineSetLimit
        case .paths: .plansHeadlinePaths
        case .booth: .plansHeadlineBooth
        case .export: .plansHeadlineExport
        case .sync: .plansHeadlineSync
        case let .bigImport(transitions): .plansHeadlineBigImport(transitions)
        }
    }

    private var line: LocalizedStringResource {
        switch reason {
        case .onboarding, .upgrade: .plansLineOnboarding
        case .transitionLimit: .plansLineTransitionLimit
        case .setLimit: .plansLineSetLimit
        case .paths: .plansLinePaths
        case .booth: .plansLineBooth
        case .export: .plansLineExport
        case .sync: .plansLineSync
        case .bigImport: .plansLineBigImport
        }
    }
}
