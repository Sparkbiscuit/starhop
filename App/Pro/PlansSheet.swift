import StarhopCore
import StoreKit
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The plans screen (docs/design/plans-screen.md): Starhop Pro's paywall, everywhere it appears. A quiet sheet
/// that says what Pro adds, for the moment that brought the DJ here, over Apple's own purchase controls.
///
/// - **StoreKit draws the plans.** `SubscriptionStoreView` for the Starhop Pro group gives each plan's name,
///   length and billed price (the only price, so the most prominent), the trial and the price after it when
///   the DJ is eligible, the subscribe button in StoreKit's own words, Restore and Redeem Code, and the Terms
///   of Use and Privacy Policy (App Review 3.1.2). Yearly comes first and is selected: it ranks above monthly
///   in the group (App/Supporting/Starhop.storekit and App Store Connect), and the picker selects the highest
///   level of service. Our words never state a price or a trial, so they can't disagree with StoreKit's.
///   The plans, the subscribe button, Redeem Code and Restore are pinned at the foot; the Terms and Privacy
///   links end the scrolling content.
/// - **Above them**, scrolling: the mark, the headline and line for the reason (`PlansReason`), what
///   Pro adds with the reason's own row first, the reassurance that free keeps what you made, and Lifetime as
///   StoreKit's own compact `ProductView`.
/// - **The close.** Onboarding's is Continue Free; everywhere else the system's close (the glass ×). On the
///   Mac, a bordered button at the foot, Continue Free or Not Now, with Esc. On iPhone a swipe down closes it.
/// - **A lifetime owner** sees a short page instead: the mark, "You have Starhop Pro for good.", and Done.
///
/// Its words never name Apple Music, Spotify or SoundCloud (App Review 4.5.2). Anything that shows it goes
/// through `presentPlans` (App/Pro/PlansPresentation.swift), which also runs a stopped action's `onPro` once
/// it closes with Pro on; this view only takes the reason.
struct PlansSheet: View {
    let reason: PlansReason

    @Environment(ProStore.self) private var pro
    @Environment(\.dismiss) private var dismiss
    /// The rows' glyph column: 28pt at the default size, growing with the text.
    @ScaledMetric(relativeTo: .body) private var glyphWidth: CGFloat = 28

    var body: some View {
        NavigationStack {
            Group {
                if pro.status.plan == .lifetime {
                    lifetimeOwned
                } else {
                    store
                }
            }
            .toolbar { closeButton }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            #endif
        }
        // Bought, restored or redeemed: a success haptic, then it closes and what was stopped carries on
        // (`PlansSlot`). A lifetime owner whose subscription still renews is told by `PlansHost` once it's closed.
        .onChange(of: pro.status) { old, new in
            guard new.isPro, new != old else { return }
            #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #endif
            dismiss()
        }
        // The rating prompt never comes up over a purchase (App/Model/ReviewPrompt.swift).
        .holdsReviewPrompt(.purchase)
        .environment(\.colorScheme, .dark)
        .preferredColorScheme(.dark)
        #if os(iOS)
        .presentationDetents([.large])
        .presentationSizing(.page)
        #else
        .frame(minWidth: 480, idealWidth: 540, minHeight: 640, idealHeight: 760)
        #endif
        .accessibilityIdentifier("plans")
    }

    // MARK: - The store

    private var store: some View {
        SubscriptionStoreView(groupID: ProStore.groupID) {
            marketing
        }
        // The two plans as cards side by side, pinned at the foot with the subscribe button, Redeem Code and
        // Restore, so both billed prices are on screen however long the words above them run. The prominent
        // picker can't be pinned (its placements are the scroll view, or only its buttons in the bottom bar),
        // and in the scroll view it sat under Lifetime, below the fold (tried 2026-11-28).
        .subscriptionStoreControlStyle(.compactPicker, placement: .bottomBar)
        .subscriptionStoreControlBackground(Color.surface1)
        // The cards are solid, so the words scrolling under the pinned glass don't show through them.
        .subscriptionStorePickerItemBackground(Color.surface2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .storeButton(.visible, for: .restorePurchases, .redeemCode, .policies)
        // The close is ours, in the toolbar.
        .storeButton(.hidden, for: .cancellation)
        .subscriptionStorePolicyDestination(url: ProStore.termsURL, for: .termsOfService)
        .subscriptionStorePolicyDestination(url: ProStore.privacyURL, for: .privacyPolicy)
        // The subscribe button is the screen's one gold fill, with goldInk words (art-bar.md: never white on gold).
        .tint(Color.starGold)
        .containerBackground(Color.nightNavy, for: .subscriptionStoreFullHeight)
        .background(Color.nightNavy)
        // The subscriptions and Lifetime both: verified, finished, and Pro read again.
        .onInAppPurchaseCompletion { _, result in
            if case let .success(outcome) = result { _ = try? await pro.handle(outcome) }
        }
    }

    /// Everything above the plans, in the store view's own scroll.
    private var marketing: some View {
        VStack(spacing: 0) {
            StarhopMark(animated: true, size: 64)
                .padding(.top, 8)
            Text(headline)
                .font(.largeTitle.bold())
                .foregroundStyle(Color.ink1)
                .multilineTextAlignment(.center)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("plans.title")
                .padding(.top, 16)
            Text(line)
                .font(.body)
                .foregroundStyle(Color.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 340)
                .accessibilityIdentifier("plans.lead")
                .padding(.top, 8)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(rows, id: \.glyph) { row in
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Image(systemName: row.glyph)
                            .font(.body)
                            .foregroundStyle(Color.starGold)
                            .frame(width: glyphWidth, alignment: .leading)
                            .accessibilityHidden(true)
                        Text(row.words)
                            .font(row.isTheReason ? .body.weight(.semibold) : .body)
                            .foregroundStyle(Color.ink1)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: 360, alignment: .leading)
            .padding(.top, 24)
            Text(.plansReassurance)
                .font(.footnote)
                .foregroundStyle(Color.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 340)
                .accessibilityIdentifier("plans.reassurance")
                .padding(.top, 20)
            Rectangle()
                .fill(Color.hairline)
                .frame(height: 1)
                .frame(maxWidth: 400)
                .padding(.top, 20)
            ProductView(id: ProStore.lifetimeID)
                .productViewStyle(.compact)
                .padding(16)
                .background(Color.surface1, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .frame(maxWidth: 400)
                .accessibilityIdentifier("plans.lifetime")
                .padding(.top, 16)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity)
    }

    // MARK: - A lifetime owner

    private var lifetimeOwned: some View {
        VStack(spacing: 20) {
            Spacer()
            StarhopMark(animated: false, size: 64)
            Text(.plansLifetimeOwned)
                .font(.title2.bold())
                .foregroundStyle(Color.ink1)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("plans.lifetimeOwned")
            Button {
                dismiss()
            } label: {
                Text(.actionDone)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.goldInk)
                    .padding(.horizontal, 24)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.glassProminent)
            .tint(.starGold)
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("plans.done")
            Spacer()
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nightNavy)
    }

    // MARK: - The close

    /// Onboarding's Continue Free; elsewhere the system's close. On the Mac a bordered button at the foot.
    @ToolbarContentBuilder
    private var closeButton: some ToolbarContent {
        #if os(macOS)
        ToolbarItem(placement: .cancellationAction) {
            Button {
                dismiss()
            } label: {
                Text(reason == .onboarding ? .plansContinueFree : .plansNotNow)
            }
            .buttonStyle(.bordered)
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier(reason == .onboarding ? "plans.continueFree" : "plans.close")
        }
        #else
        ToolbarItem(placement: .topBarTrailing) {
            if reason == .onboarding, pro.status.plan != .lifetime {
                Button {
                    dismiss()
                } label: {
                    Text(.plansContinueFree)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ink1)
                }
                .accessibilityIdentifier("plans.continueFree")
            } else {
                Button(role: .close) {
                    dismiss()
                }
                .accessibilityIdentifier("plans.close")
            }
        }
        #endif
    }

    // MARK: - The words for the reason

    private struct Row {
        let glyph: String
        let words: LocalizedStringResource
        let isTheReason: Bool
    }

    private enum Feature: CaseIterable {
        case unlimited, paths, booth, exports, sync

        /// The glyphs those features already use in the app (Find a Path, Booth, Share).
        var glyph: String {
            switch self {
            case .unlimited: "infinity"
            case .paths: "point.topleft.down.to.point.bottomright.curvepath"
            case .booth: "headphones"
            case .exports: "square.and.arrow.up"
            case .sync: "icloud"
            }
        }

        var words: LocalizedStringResource {
            switch self {
            case .unlimited: .plansRowUnlimited
            case .paths: .plansRowPaths
            case .booth: .plansRowBooth
            case .exports: .plansRowExports
            case .sync: .plansRowSync
            }
        }
    }

    /// The reason's own feature, which leads the rows in semibold; none for onboarding and Starhop Pro….
    private var leading: Feature? {
        switch reason {
        case .onboarding, .upgrade: nil
        case .transitionLimit, .setLimit, .bigImport: .unlimited
        case .paths: .paths
        case .booth: .booth
        case .export: .exports
        case .sync: .sync
        }
    }

    /// What Pro adds: the reason's row first, the others in their usual order.
    private var rows: [Row] {
        let lead = leading
        let ordered = (lead.map { [$0] } ?? []) + Feature.allCases.filter { $0 != lead }
        return ordered.map { Row(glyph: $0.glyph, words: $0.words, isTheReason: $0 == lead) }
    }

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
