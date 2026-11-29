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
///   the DJ is eligible, the subscribe button in StoreKit's own words, Redeem Code, and the Terms
///   of Use and Privacy Policy (App Review 3.1.2). Yearly comes first and is selected: it ranks above monthly
///   in the group (App/Supporting/Starhop.storekit and App Store Connect), and the picker selects the highest
///   level of service. Our words never state a price or a trial, so they can't disagree with StoreKit's.
///   The plans, the subscribe button and Redeem Code are pinned at the foot; the Terms and Privacy links end
///   the scrolling content.
/// - **Above them**, scrolling: the mark, the headline and line for the reason (`PlansReason`), what
///   Pro adds with the reason's own row first, the reassurance that free keeps what you made, and Lifetime as
///   StoreKit's own compact `ProductView`.
/// - **The close.** Onboarding's is Continue Free; everywhere else the system's close (the glass ×). On the
///   Mac, a bordered button at the foot, Continue Free or Not Now, with Esc. On iPhone a swipe down closes it.
/// - **Restore Purchases** is ours, across from the close (StoreKit's hands nothing back). A restore that
///   finds nothing, a failed purchase and one waiting for approval (Ask to Buy) each say so in an alert;
///   anything that turns Pro on closes the sheet.
/// - **iCloud sync** is listed only when this launch would sync on Pro (`rows`).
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
    /// What the last purchase or restore that didn't turn Pro on came to, and whether it's on screen.
    @State private var note: Note?
    @State private var showsNote = false
    /// The real text size, which the store's controls cap and the marketing content above them restores.
    @Environment(\.dynamicTypeSize) private var typeSize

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
            #endif
        }
        .alert(Text(note?.words ?? .plansPurchaseFailed), isPresented: $showsNote) {}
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

    /// The plans, pinned at the foot by the store view itself (its bottom bar): the two cards, the subscribe
    /// button and Redeem Code, with the Terms of Use and Privacy Policy at the end of the scrolling words.
    ///
    /// The bar is solid night, not the store's default blur: `.scrollEdgeEffectStyle(.hard, for: .bottom)` and
    /// the nightNavy control background keep Lifetime from showing through the cards. Above the bar the words
    /// fade to night over 32pt (`fadeMask`, a gradient mask on the scroll view's foot, not a drawn bar), so no
    /// row ever shows cut flat; the scroll content ends 32pt higher to match, so at the end of the scroll
    /// nothing sits in the fade. At the top the words dissolve under Restore Purchases and Continue Free (the
    /// `.soft` edge, and the mask's top 32pt) rather than showing between them. The controls' text stops growing at accessibility1
    /// (`storeModifiers`), which keeps a price whole; the words above them keep the real size
    /// (`marketing.dynamicTypeSize`).
    ///
    /// On the Mac the hard edge draws the bar a shade lighter than the night, and nothing we set reaches it
    /// (2026-11-28: a nightNavy presentation background and the soft style leave it; hiding the edge lets
    /// Lifetime and the Terms show between the cards), so there the words fade to the night just above it.
    ///
    /// At accessibility sizes the controls aren't pinned: even capped they take most of the screen, so they
    /// scroll with the words (the store's own picker, Terms and Privacy included).
    @ViewBuilder
    private var store: some View {
        if typeSize.isAccessibilitySize {
            storeModifiers(
                SubscriptionStoreView(groupID: ProStore.groupID) { marketing.dynamicTypeSize(typeSize) }
                    .subscriptionStoreControlStyle(.picker)
            )
            .scrollEdgeEffectStyle(.soft, for: .top)
            .onScrollGeometryChange(for: EdgeInsets.self) { geometry in
                geometry.contentInsets
            } action: { _, insets in
                scrollInsets = insets
            }
            .mask { fadeMask(pinned: false) }
            .background(Color.nightNavy.ignoresSafeArea())
        } else {
            storeModifiers(
                SubscriptionStoreView(groupID: ProStore.groupID) { marketing.dynamicTypeSize(typeSize) }
                    .subscriptionStoreControlStyle(.compactPicker, placement: .bottomBar)
            )
            .scrollEdgeEffectStyle(.soft, for: .top)
            .scrollEdgeEffectStyle(.hard, for: .bottom)
            .contentMargins(.bottom, Self.fade, for: .scrollContent)
            .onScrollGeometryChange(for: EdgeInsets.self) { geometry in
                geometry.contentInsets
            } action: { _, insets in
                scrollInsets = insets
            }
            .mask { fadeMask(pinned: true) }
            .background(Color.nightNavy.ignoresSafeArea())
        }
    }

    /// How far the words fade to night, under the toolbar and above the pinned plans.
    private static let fade: CGFloat = 32

    /// The store's scroll view's insets, as it reports them: at the top the toolbar; at the foot the pinned
    /// plans, the home indicator's room and, on iOS, the fade's 32pt of content margin (the Mac reports the
    /// plans' room alone: 270pt in a 643pt sheet, 2026-11-28). Zero until it reports.
    @State private var scrollInsets = EdgeInsets()

    /// Clear under the toolbar, then a 32pt gradient to opaque that ends where the words start, so a title
    /// scrolled up dissolves before it reaches Restore Purchases and the close; opaque over the words; and,
    /// with the plans pinned, a 32pt gradient back to clear just above them, so the words fade into the night
    /// (the sheet's nightNavy), with the plans themselves opaque.
    /// The Mac's sheet has its buttons at the foot and nothing over the words, so no fade at the top.
    private func fadeMask(pinned: Bool) -> some View {
        let top = scrollInsets.top > Self.fade ? scrollInsets.top - Self.fade : nil
        #if os(macOS)
        let bottom = pinned ? scrollInsets.bottom : 0
        #else
        let bottom = pinned ? max(0, scrollInsets.bottom - Self.fade) : 0
        #endif
        return VStack(spacing: 0) {
            if let top {
                Color.clear
                    .frame(height: top)
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.fade)
            }
            Color.black
            if bottom > 0 {
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.fade)
                // The pinned plans, whole.
                Color.black
                    .frame(height: bottom)
            }
        }
        .ignoresSafeArea()
    }

    private func storeModifiers(_ view: some View) -> some View {
        view
            // Solid night under the subscribe button and Redeem Code; the hard scroll edge above does the
            // same for the cards.
            .subscriptionStoreControlBackground(Color.nightNavy)
            // The cards are solid too.
            .subscriptionStorePickerItemBackground(Color.surface2, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .storeButton(.visible, for: .redeemCode, .policies)
            // The close and Restore Purchases are ours, in the toolbar: StoreKit's Restore hands nothing back, so
            // it couldn't say when there was nothing to restore.
            .storeButton(.hidden, for: .cancellation, .restorePurchases)
            .subscriptionStorePolicyDestination(url: ProStore.termsURL, for: .termsOfService)
            .subscriptionStorePolicyDestination(url: ProStore.privacyURL, for: .privacyPolicy)
            // The Terms and Privacy links in ink2, not the gold tint.
            .subscriptionStorePolicyForegroundStyle(Color.ink2)
            // The subscribe button is the screen's one gold fill, with goldInk words (art-bar.md: never white on gold).
            // The picker takes the same tint for its plan names and selected ring: StoreKit tints the two together.
            .tint(Color.starGold)
            // The store's controls stop growing at accessibility1 (a price breaks mid-number past it); the
            // marketing content restores the real size (`marketing`).
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .containerBackground(Color.nightNavy, for: .subscriptionStoreFullHeight)
            .background(Color.nightNavy)
            // The subscriptions and Lifetime both: verified, finished, and Pro read again (the sheet then closes).
            // Waiting for approval or failed, it says so; cancelled, nothing.
            .onInAppPurchaseCompletion { _, result in
                switch result {
                case let .success(outcome):
                    do {
                        if try await pro.handle(outcome) == .pending { say(.pending) }
                    } catch {
                        say(.purchaseFailed)
                    }
                case let .failure(error):
                    if case StoreKitError.userCancelled = error { return }
                    say(.purchaseFailed)
                }
            }
    }

    // MARK: - What happened

    /// A purchase or restore that didn't turn Pro on, said in an alert. A success says nothing: the sheet closes.
    private enum Note {
        case purchaseFailed
        case pending
        case nothingToRestore
        case restoreFailed

        var words: LocalizedStringResource {
            switch self {
            case .purchaseFailed: .plansPurchaseFailed
            case .pending: .plansPurchasePending
            case .nothingToRestore: .proRestoreNothing
            case .restoreFailed: .proRestoreFailed
            }
        }
    }

    private func say(_ what: Note) {
        note = what
        showsNote = true
    }

    /// Restore Purchases: asks the App Store for this Apple Account's purchases. Pro coming on closes the sheet.
    private func restore() {
        Task {
            do {
                try await pro.restore()
                if !pro.isPro { say(.nothingToRestore) }
            } catch StoreKitError.userCancelled {
                // Cancelled at the App Store's sign-in: nothing to say.
            } catch {
                say(.restoreFailed)
            }
        }
    }

    private var restoreButton: some View {
        Button {
            restore()
        } label: {
            if pro.isBusy {
                ProgressView()
                    .controlSize(.small)
            } else {
                Text(.proRestorePurchases)
            }
        }
        .disabled(pro.isBusy)
        .accessibilityLabel(Text(.proRestorePurchases))
        .accessibilityIdentifier("plans.restore")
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
                        // ink2: the subscribe button is the screen's one gold (rows.md 6).
                        Image(systemName: row.glyph)
                            .font(.body)
                            .foregroundStyle(Color.ink2)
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
            // Lifetime on the night, set off by space: no hairline over it and no tile under it.
            // Its price button in ink1: Try It Free is the screen's one gold (rows.md 6).
            ProductView(id: ProStore.lifetimeID)
                .productViewStyle(.compact)
                .tint(Color.ink1)
                .frame(maxWidth: 400)
                .accessibilityIdentifier("plans.lifetime")
                .padding(.top, 32)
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
    /// Restore Purchases across from it, while there's something to buy.
    @ToolbarContentBuilder
    private var closeButton: some ToolbarContent {
        #if os(macOS)
        if pro.status.plan != .lifetime {
            ToolbarItem(placement: .cancellationAction) {
                restoreButton
                    .buttonStyle(.bordered)
            }
        }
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
        if pro.status.plan != .lifetime {
            ToolbarItem(placement: .topBarLeading) {
                restoreButton
                    .font(.body)
                    .foregroundStyle(Color.ink1)
                    // The bar's words stay at the default size, as the system caps a bar's, so Restore
                    // Purchases and Continue Free both fit across a phone at the largest sizes (at AX5
                    // Continue Free went into the overflow menu); a long press shows them large.
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .accessibilityShowsLargeContentViewer()
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if reason == .onboarding, pro.status.plan != .lifetime {
                Button {
                    dismiss()
                } label: {
                    Text(.plansContinueFree)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ink1)
                }
                .dynamicTypeSize(...DynamicTypeSize.large)
                .accessibilityShowsLargeContentViewer()
                .accessibilityIdentifier("plans.continueFree")
            } else {
                Button(role: .close) {
                    dismiss()
                }
                // An ink1 ×, like Restore Purchases across from it: Try It Free is the one gold.
                .tint(Color.ink1)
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

    /// What Pro adds: the reason's row first, the others in their usual order. iCloud sync only when this
    /// launch would sync on Pro (`SyncModel.syncsOnPro`): a Release build before sync ships
    /// (`SyncLaunch.isOnInRelease`) never lists it, so a reviewer never sees a feature that isn't there. Its
    /// own reason only comes from the sync line's See Plans, which sync that can't run never shows.
    private var rows: [Row] {
        let lead = leading
        let listed = Feature.allCases.filter { $0 != .sync || SyncModel.shared.syncsOnPro }
        let ordered = (lead.map { [$0] } ?? []) + listed.filter { $0 != lead }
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
