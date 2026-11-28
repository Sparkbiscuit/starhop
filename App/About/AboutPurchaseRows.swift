import StoreKit
import SwiftUI

/// About Starhop's purchase rows (App Review asks for them; docs/spec/monetization.md): Restore Purchases,
/// Redeem Code and Manage Subscriptions, in one grouped section between the three page links and the
/// Acknowledgements. The same view serves iPhone, iPad and the Mac's About tab.
///
/// - **Restore Purchases** asks the App Store for this Apple Account's transactions (`ProStore.restore`); a
///   line under the rows says when there was nothing to restore or the App Store couldn't be reached.
/// - **Redeem Code** opens the App Store's offer code sheet from here, since About is itself a sheet (or the
///   Mac's Settings window) and the window's own can't come up over it.
/// - **Manage Subscriptions** opens the system's sheet on iPhone and iPad, and the App Store's page on the Mac.
/// - A lifetime owner whose subscription still renews is told so under the rows (A1's note).
///
/// The rating prompt stays away while a purchase or restore is in flight.
struct AboutPurchaseRows: View {
    @Environment(ProStore.self) private var pro
    @Environment(\.openURL) private var openURL
    @State private var isRedeeming = false
    @State private var isManaging = false
    @State private var restoreNote: RestoreNote?

    private enum RestoreNote {
        case nothing
        case failed
    }

    var body: some View {
        Section {
            Button {
                restore()
            } label: {
                row(.proRestorePurchases, busy: pro.isBusy)
            }
            .buttonStyle(.plain)
            .disabled(pro.isBusy)
            .accessibilityIdentifier("about.restorePurchases")
            Button {
                isRedeeming = true
            } label: {
                row(.commandRedeemCode)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("about.redeemCode")
            Button {
                #if os(iOS)
                isManaging = true
                #else
                openURL(ProStore.manageSubscriptionsURL)
                #endif
            } label: {
                row(.proManageSubscriptions, leaves: true)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("about.manageSubscription")
        } footer: {
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(Color.ink2)
                    .accessibilityIdentifier("about.purchaseNote")
            }
        }
        .aboutRowSurface()
        .redeemOfferCode(isPresented: $isRedeeming, store: pro)
        #if os(iOS)
        .manageSubscriptionsSheet(isPresented: $isManaging)
        #endif
        .onChange(of: isManaging) { _, managing in
            if !managing { Task { await pro.refresh() } }
        }
        .modifier(PurchaseHold(isHeld: pro.isBusy || isRedeeming))
    }

    /// Under the rows: what a restore found, or the note to a lifetime owner still paying for a subscription.
    private var footer: LocalizedStringResource? {
        if pro.hasRedundantSubscription { return .proLifetimeNoteMessage }
        switch restoreNote {
        case .nothing: return .proRestoreNothing
        case .failed: return .proRestoreFailed
        case nil: return nil
        }
    }

    private func restore() {
        restoreNote = nil
        Task {
            do {
                try await pro.restore()
                restoreNote = pro.isPro ? nil : .nothing
            } catch StoreKitError.userCancelled {
                // Cancelled at the App Store's sign-in: nothing to say.
            } catch {
                restoreNote = .failed
            }
        }
    }

    /// A row's words, with a spinner while busy, or the arrow that says it leaves for the App Store.
    private func row(_ title: LocalizedStringResource, busy: Bool = false, leaves: Bool = false) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(Color.primary)
            Spacer(minLength: 8)
            if busy {
                ProgressView()
                    .controlSize(.small)
            } else if leaves {
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ink3)
                    .accessibilityHidden(true)
            }
        }
        .frame(minHeight: 28)
        .contentShape(Rectangle())
    }
}

/// Holds the rating prompt while a purchase, restore or code is in flight (`holdsReviewPrompt(.purchase)`, by
/// hand, since the rows stay on screen around it).
private struct PurchaseHold: ViewModifier {
    let isHeld: Bool
    @State private var holding = false

    func body(content: Content) -> some View {
        content
            .onChange(of: isHeld, initial: true) { _, held in
                guard held != holding else { return }
                holding = held
                if held { ReviewPrompt.shared.hold(.purchase) } else { ReviewPrompt.shared.release(.purchase) }
            }
            .onDisappear {
                if holding {
                    holding = false
                    ReviewPrompt.shared.release(.purchase)
                }
            }
    }
}
