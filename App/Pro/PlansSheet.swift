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
///   Mac, the word at the foot's leading edge, Continue Free or Not Now, with Esc. On iPhone a swipe down closes it.
///   Where the free plan can carry on (`continueFree`: a shared set's Add, share-links.md), Continue Free takes the
///   ×'s place as onboarding's does, and Not Now's on the Mac. Only Continue Free carries on; a swipe, the close or
///   Escape backs out and nothing happens (`PlansSlot`).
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
    /// Tells the presenter the person picked Continue Free, so its `onFree` runs once the sheet closes. Nil when
    /// nothing carries on within the free plan.
    var continueFree: PlansContinuation? = nil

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
            #if os(iOS)
            .toolbar { closeButton }
            .navigationBarTitleDisplayMode(.inline)
            #else
            .safeAreaInset(edge: .bottom, spacing: 0) { macFoot }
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
    /// the nightNavy control background keep Lifetime from showing through the cards. The words fade to night
    /// at both ends (`fadeMask`, a gradient mask, not a drawn bar), measured from the controls rather than the
    /// scroll view's frame, which runs under them (the group A gate, 2026-11-28): above the plans the words are
    /// night by the cards' top edge (the Mac: the bar's), over the 32pt above it, so nothing meets a card
    /// half-drawn; the scroll content ends 32pt higher to match, so at the end of the scroll nothing sits in the
    /// fade. At the top (iOS) the mask is clear across Restore Purchases and the close, so no word shows between
    /// them, and the words fade in under them over 32pt once they've scrolled that far. The controls' text stops
    /// growing at accessibility1 (`storeModifiers`), which keeps a price whole; the words above them keep the
    /// real size (`marketing.dynamicTypeSize`).
    ///
    /// On the Mac the hard edge draws the bar a shade lighter than the night, and nothing we set reaches it
    /// (2026-11-28: a nightNavy presentation background and the soft style leave it; hiding the edge lets
    /// Lifetime and the Terms show between the cards), so there the words are night by the bar's top edge.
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
            .onScrollGeometryChange(for: ScrollFrame.self, of: ScrollFrame.init) { _, frame in
                scrollFrame = frame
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
            .onScrollGeometryChange(for: ScrollFrame.self, of: ScrollFrame.init) { _, frame in
                scrollFrame = frame
            }
            .onScrollGeometryChange(for: CGFloat.self, of: { -$0.contentOffset.y }) { _, top in
                contentTop.y = top
            }
            .mask { fadeMask(pinned: true) }
            .background(Color.nightNavy.ignoresSafeArea())
            #if DEBUG
            .modifier(StartsScrolled())
            #endif
        }
    }

    /// How far the words fade to night, under the toolbar and above the pinned plans.
    nonisolated static let fade: CGFloat = 32

    /// The store's scroll view as it reports itself, which the fades are measured from. Zero until it reports.
    @State private var scrollFrame = ScrollFrame()

    /// The top of the scroll's content, down from the scroll view's top: under the top inset at rest, higher as
    /// it scrolls. Apart from `scrollFrame`, which settles once the words have scrolled the fade's depth, so a
    /// scroll redraws only the words' cut (`WordsCut`), not the sheet.
    @Observable
    fileprivate final class ContentTop {
        var y: CGFloat = 0
    }

    @State private var contentTop = ContentTop()

    /// What the fades are measured from (`fadeMask`).
    private struct ScrollFrame: Equatable {
        /// At the top, the bar Restore Purchases and the close sit in (iOS); at the foot, the pinned plans from
        /// the top edge of their cards (the Mac: of their bar) down.
        var insets = EdgeInsets()
        /// How far the words have scrolled up from where they rest, up to the fade.
        var scrolled: CGFloat = 0
        /// The cards' top edge (the Mac: the bar's), down from the scroll view's top, which is the sheet's: the
        /// room the words show in (`containerSize`, between the insets) under the top inset, and on iOS the
        /// fade's content margin, which the foot inset holds (`footMargin`). Zero until it reports.
        var plansTop: CGFloat = 0

        init() {}

        init(_ geometry: ScrollGeometry) {
            insets = geometry.contentInsets
            scrolled = min(PlansSheet.fade, max(0, geometry.contentOffset.y + geometry.contentInsets.top))
            plansTop = geometry.containerSize.height + geometry.contentInsets.top + PlansSheet.footMargin
        }
    }

    /// The words' mask, over the store view's whole frame: clear across the bar that holds Restore Purchases and
    /// the close (iOS; the Mac has none, its top inset is 0), then fading in under it, or under the Mac sheet's
    /// top edge, over as far as the words have scrolled, up to 32pt (at rest nothing is faded); opaque over the
    /// words; and, with the plans pinned, fading out over the 32pt above them to clear at the cards' top edge
    /// (the Mac: the bar's), with the plans themselves opaque. The fades ease (`ease`), and the 8pt nearest a
    /// control or the edge are night. The Mac's top fade: "Starhop Pro" scrolled up was cut flat by the sheet's
    /// edge (the group A reshoot, 2026-11-29).
    private func fadeMask(pinned: Bool) -> some View {
        GeometryReader { proxy in
            LinearGradient(stops: maskStops(height: proxy.size.height, pinned: pinned), startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
    }

    /// `fadeMask`'s stops, top to bottom, in a mask `height` tall.
    private func maskStops(height: CGFloat, pinned: Bool) -> [Gradient.Stop] {
        guard height > 0 else { return [Gradient.Stop(color: .black, location: 0), Gradient.Stop(color: .black, location: 1)] }
        var stops: [Gradient.Stop] = []
        func add(_ opacity: Double, at y: CGFloat) {
            // In order down the mask, whatever the sheet's size.
            let location = max(stops.last?.location ?? 0, min(1, max(0, y / height)))
            stops.append(Gradient.Stop(color: .black.opacity(opacity), location: location))
        }
        let bar = scrollFrame.insets.top
        add(0, at: 0)
        // The fade read up from the words, so its night is the 8pt nearest the bar or the edge, as at the foot.
        for (through, shown) in Self.ease.reversed() {
            add(shown, at: bar + (1 - through) * scrollFrame.scrolled)
        }
        if pinned {
            // As at the top, the foot fade deepens as the words scroll, up to 32pt: at rest nothing is faded,
            // and the words' cut (`WordsCut`) alone ends them, never through a block (2026-11-29: at rest
            // the reassurance faded mid-line above the iPad's cards).
            let plans = height - scrollFrame.insets.bottom + Self.footMargin
            let depth = scrollFrame.scrolled
            for (through, shown) in Self.ease {
                add(shown, at: plans - depth + through * depth)
            }
            add(1, at: plans)
        }
        add(1, at: height)
        return stops
    }

    /// How far below the foot inset's edge the controls start. On iOS the inset holds the fade's 32pt of content
    /// margin as well as the plans, so the cards' top edge is that much lower (an iPhone 17 Pro sheet, 812pt: the
    /// inset 301pt, the cards' top 543pt down). On the Mac the inset is the plans' bar alone, and the bar's
    /// lighter shade starts at its edge, 32pt over the cards (643pt: the inset 270pt, the bar's top 373pt down).
    /// Measured 2026-11-29.
    #if os(macOS)
    nonisolated private static let footMargin: CGFloat = 0
    #else
    nonisolated private static let footMargin: CGFloat = fade
    #endif

    /// A fade's curve: how far through it, and how much of the words show there. A smoothstep from all to none
    /// over its first 24pt, then night for the 8pt nearest the control: ended at the edge itself, a line of
    /// text just above the cards still showed faintly, cut by their corners (2026-11-29).
    private static let ease: [(CGFloat, Double)] = [(0, 1), (0.1875, 0.84), (0.375, 0.5), (0.5625, 0.16), (0.75, 0), (1, 0)]
    /// The night at the end of a fade, nearest the control: the last quarter of `ease`.
    static let night: CGFloat = fade * 0.25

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

    /// Everything above the plans, in the store view's own scroll. With the plans pinned, it ends where the
    /// store's foot fade (`fadeMask`) reaches night, `night` above the cards' top edge (`plansTop`), cut at the
    /// source: with the store's mask alone, the top of Lifetime's line still showed faintly in those last points,
    /// cut by the cards' corners, past the mask (drawn, it seems, by the bar's hard edge effect, which the mask
    /// doesn't reach) (2026-11-29).
    ///
    /// The cut never falls through a block (2026-11-29): the reassurance or Lifetime that would be cut, or, once
    /// the words scroll, reach into the foot fade, is held back whole until it has scrolled clear, then shows. At
    /// rest the foot fade is none (`maskStops`), so a block that fits above the cut shows whole and unfaded. At
    /// rest on iPhone, Lifetime's price button was cut in half (its glass draws past the mask, so the cut alone
    /// took it), and on iPad the reassurance's second line faded mid-line.
    private var marketing: some View {
        marketingWords
            .mask {
                WordsCut(
                    contentTop: contentTop,
                    // The night above the cards deepens with the fade: none at rest, where the cut is the
                    // cards' top edge, so a block that ends just above them shows (the iPad's reassurance).
                    at: typeSize.isAccessibilitySize || scrollFrame.plansTop <= 0
                        ? nil : scrollFrame.plansTop - Self.night * scrollFrame.scrolled / Self.fade,
                    blocks: [reassuranceFrame, lifetimeFrame],
                    fadeDepth: scrollFrame.scrolled
                )
            }
    }

    /// Where the reassurance and Lifetime sit in the words (`wordsSpace`), for `WordsCut`.
    @State private var reassuranceFrame = CGRect.zero
    @State private var lifetimeFrame = CGRect.zero
    private static let wordsSpace = "plans.words"

    /// The words' mask: clear from `at` (down from the scroll view's top) on, or none with no `at`. The words
    /// start where the scroll's content does (`contentTop`): StoreKit draws them in a view of their own, where
    /// the scroll view's coordinate space doesn't reach, and measured from there the cut fell below the cards.
    /// A block (in the words' own space) that reaches past the fade's start above `at` is cut at its top, whole.
    private struct WordsCut: View {
        let contentTop: ContentTop
        let at: CGFloat?
        let blocks: [CGRect]
        /// How deep the foot fade is: none at rest, up to 32pt as the words scroll (`maskStops`).
        let fadeDepth: CGFloat

        var body: some View {
            GeometryReader { proxy in
                let height = proxy.size.height
                Color.black
                    .frame(height: min(height, max(0, shown(height))))
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }

        private func shown(_ height: CGFloat) -> CGFloat {
            guard let at else { return height }
            let cut = at - contentTop.y
            // The fade's start: from here down to the cut the words are fading (`ease`, all but its night).
            let fadeTop = cut - max(0, fadeDepth - PlansSheet.night)
            var shown = cut
            for block in blocks where block.height > 0 && block.minY < cut && block.maxY > fadeTop {
                shown = min(shown, block.minY)
            }
            return shown
        }
    }

    private var marketingWords: some View {
        VStack(spacing: 0) {
            AppIconTile(size: 64)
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
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.wordsSpace)) } action: { reassuranceFrame = $0 }
                .padding(.top, 20)
            // Lifetime on the night, set off by space: no hairline over it and no tile under it.
            // Its price button in ink1: Try It Free is the screen's one gold (rows.md 6).
            ProductView(id: ProStore.lifetimeID)
                .productViewStyle(.compact)
                .tint(Color.ink1)
                .frame(maxWidth: 400)
                .accessibilityIdentifier("plans.lifetime")
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.wordsSpace)) } action: { lifetimeFrame = $0 }
                .padding(.top, 32)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity)
        .coordinateSpace(.named(Self.wordsSpace))
    }

    // MARK: - A lifetime owner

    private var lifetimeOwned: some View {
        VStack(spacing: 20) {
            Spacer()
            AppIconTile(size: 64)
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

    /// Onboarding's close, and where the free plan can carry on, the one way to.
    private var offersContinueFree: Bool {
        reason == .onboarding || continueFree != nil
    }

    /// Continue Free: closes the sheet and, where something waits on it, lets that carry on within the free plan.
    private func chooseFree() {
        continueFree?()
        dismiss()
    }

    #if os(iOS)
    /// Onboarding's Continue Free, and where the free plan can carry on; elsewhere the system's close. Restore
    /// Purchases across from it, while there's something to buy.
    @ToolbarContentBuilder
    private var closeButton: some ToolbarContent {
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
            if offersContinueFree, pro.status.plan != .lifetime {
                Button {
                    chooseFree()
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
    }
    #else
    /// The Mac's foot, under the plans: what iOS has in its bar, in the Mac's place for a sheet's buttons. The
    /// close at the leading edge, Continue Free in onboarding or Not Now elsewhere, with Esc. Where the free plan
    /// can carry on, Continue Free takes Not Now's place, as on iPhone, and Esc backs out (`escapeBacksOut`); Restore Purchases
    /// at the trailing edge while there's something to buy. Both are the system's glass buttons, large, as on
    /// iPhone and iPad, in `ink1`: the macOS 26 control, not a template's filled pill (art-bar.md 16), and the
    /// subscribe button stays the screen's one gold. A row of our own, not the sheet's toolbar, whose
    /// cancellation place shows only one of two buttons (the group A gate, 2026-11-28). Bare words until
    /// 2026-11-29, when they read as unfinished beside the store's own buttons.
    private var macFoot: some View {
        GlassEffectContainer {
            HStack(spacing: 16) {
                Button {
                    if leadsWithContinueFree { chooseFree() } else { dismiss() }
                } label: {
                    Text(leadsWithContinueFree ? .plansContinueFree : .plansNotNow)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.ink1)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                // Where Continue Free carries something on, Escape mustn't: it backs out instead.
                .keyboardShortcut(carriesOnFree ? nil : .cancelAction)
                .accessibilityIdentifier(leadsWithContinueFree ? "plans.continueFree" : "plans.close")
                Spacer(minLength: 0)
                if pro.status.plan != .lifetime {
                    restoreButton
                        .buttonStyle(.glass)
                        .controlSize(.large)
                        .font(.body)
                        .foregroundStyle(Color.ink1)
                }
            }
        }
        .background {
            if carriesOnFree { escapeBacksOut }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(Color.nightNavy)
    }

    /// The free plan carries something on (a shared set's Add): Continue Free in Not Now's place.
    private var carriesOnFree: Bool {
        reason != .onboarding && continueFree != nil && pro.status.plan != .lifetime
    }

    /// The leading word is Continue Free: onboarding's close, or where the free plan carries something on.
    private var leadsWithContinueFree: Bool {
        reason == .onboarding || carriesOnFree
    }

    /// Escape, where Continue Free has Not Now's place: backs out as a swipe does on iPhone, and nothing carries
    /// on. A button nobody sees, clicks or reaches with VoiceOver, there only for its shortcut.
    private var escapeBacksOut: some View {
        Button {
            dismiss()
        } label: {
            Text(.plansNotNow)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
    #endif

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
    /// launch would sync on Pro (`SyncModel.syncsOnPro`): a Release build with sync switched off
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

#if DEBUG
/// `-StarhopPlansScrolled YES`: the plans screen opens scrolled to the end of its words, for the shots of the
/// fades (Tools/shots/routes/onboarding.txt).
private struct StartsScrolled: ViewModifier {
    func body(content: Content) -> some View {
        if DebugFlags.bool("StarhopPlansScrolled") {
            content.defaultScrollAnchor(.bottom, for: .initialOffset)
        } else {
            content
        }
    }
}
#endif
