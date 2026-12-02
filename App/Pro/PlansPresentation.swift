import Observation
import StarhopCore
import StoreKit
import SwiftUI

// How the app asks for the plans sheet (docs/spec/monetization.md, When it appears). Two things, both in the
// environment of every view in a window:
//
// - `presentPlans(_ reason:onPro:)` puts the plans sheet up, saying why (`PlansReason`). Onboarding's end
//   calls it with `.onboarding`, and every gate below calls it when it stops something. `onPro`, if given,
//   runs when the sheet closes with Pro on (bought, restored or redeemed), so what was stopped can carry on;
//   `onFree`, for what carries on within the free plan (a shared set's songs), runs only when the person picks
//   the sheet's Continue Free, which it shows when there's an `onFree`. Closing it any other way (a swipe, the
//   close, Escape) runs nothing: the stopped action doesn't happen.
// - `proGate(_ use:onPro:)` asks the free plan before something is added or a Pro feature opens (`PlanUse`):
//   true when it's allowed, and otherwise it calls `presentPlans` with the reason and is false. Every entry
//   point asks it first; the store never does, so imports, sync from another device and undo always pass.
//
// A window can't put a sheet up from under one that's open, so every request goes to the newest presenter in
// the window (`PlansSlot.topmost`): the window's own (`PlansHost`, `AppModel.plans`), or that of the newest
// sheet or cover open over it that can gate (`presentsPlans()`). Menus and links, outside any view, ask the
// window's `AppModel.allows(_:)` and land in the same place. While a plans sheet is up, another request is
// ignored.

/// What runs once the plans sheet closes with Pro on.
typealias PlansContinuation = @MainActor () -> Void

/// The plans sheet a presenter shows, if any: the window's (`AppModel.plans`) or a sheet's own.
@Observable @MainActor
final class PlansSlot {
    struct Request: Identifiable {
        let id = UUID()
        let reason: PlansReason
        let onPro: PlansContinuation?
        var onFree: PlansContinuation?
    }

    /// The sheet's item.
    var request: Request?
    /// The request on screen, kept past the sheet's binding clearing it, for `didDismiss(isPro:)`.
    @ObservationIgnored private var shown: Request?
    /// Continue Free was picked on the sheet that's up (`continueFree()`).
    @ObservationIgnored private var choseFree = false
    /// The presenters of the sheets and covers open over this window, newest last (`presentsPlans()`).
    @ObservationIgnored private var sheets: [PlansSlot] = []

    nonisolated init() {}

    /// Where a request from outside any view (a menu, a link, a model) goes: the newest sheet's presenter, since
    /// a window can't put a sheet up from under one that's open, else this one.
    var topmost: PlansSlot {
        sheets.last ?? self
    }

    func addSheet(_ slot: PlansSlot) {
        sheets.removeAll { $0 === slot }
        sheets.append(slot)
    }

    func removeSheet(_ slot: PlansSlot) {
        sheets.removeAll { $0 === slot }
    }

    /// Puts the plans sheet up for `reason`, unless one is up already.
    func present(_ reason: PlansReason, onPro: PlansContinuation? = nil, onFree: PlansContinuation? = nil) {
        guard request == nil, shown == nil else { return }
        let request = Request(reason: reason, onPro: onPro, onFree: onFree)
        shown = request
        choseFree = false
        self.request = request
    }

    /// The person picked Continue Free on the sheet that's up: once it closes, `onFree` runs.
    func continueFree() {
        choseFree = shown != nil
    }

    /// What the sheet's Continue Free calls for `request`: nil when nothing waits on the free plan, so the sheet
    /// keeps its usual close.
    func continueFreeAction(for request: Request) -> PlansContinuation? {
        guard request.onFree != nil else { return nil }
        return { [weak self] in self?.continueFree() }
    }

    /// The sheet closed: what was stopped carries on if Pro is on now; without it, `onFree` runs only if the
    /// person picked Continue Free. A swipe, the close or Escape runs nothing.
    func didDismiss(isPro: Bool) {
        let closed = shown
        let choseFree = choseFree
        shown = nil
        self.choseFree = false
        if isPro { closed?.onPro?() } else if choseFree { closed?.onFree?() }
    }
}

/// `presentPlans(_:onPro:)`: puts the plans sheet up over the view that asks, saying why.
struct PresentPlansAction: Sendable {
    private let action: @MainActor @Sendable (PlansReason, PlansContinuation?, PlansContinuation?) -> Void

    init(_ action: @escaping @MainActor @Sendable (PlansReason, PlansContinuation?, PlansContinuation?) -> Void) {
        self.action = action
    }

    /// - Parameters:
    ///   - reason: why it's up, for its headline.
    ///   - onPro: runs when the sheet closes with Pro on, so what was stopped can carry on.
    ///   - onFree: runs when the person picks Continue Free, which the sheet shows when this is given. Any
    ///     other close runs nothing.
    @MainActor func callAsFunction(_ reason: PlansReason, onPro: PlansContinuation? = nil, onFree: PlansContinuation? = nil) {
        action(reason, onPro, onFree)
    }
}

/// `proGate(_:)`: the free plan, asked at an entry point. True when `use` is allowed; otherwise the plans sheet
/// comes up with the reason, and it's false.
struct ProGate: Sendable {
    private let pro: ProStore?
    private let library: LibraryModel?
    private let presenter: PresentPlansAction

    /// No store (previews and the like): everything is allowed and nothing is presented.
    static let allowAll = ProGate(pro: nil, library: nil, present: PresentPlansAction { _, _, _ in })

    init(pro: ProStore?, library: LibraryModel?, present: PresentPlansAction) {
        self.pro = pro
        self.library = library
        self.presenter = present
    }

    /// Puts the plans sheet up with `reason`, through the presenter this gate belongs to. `onFree` runs if the
    /// person picks its Continue Free; any other close without Pro runs nothing.
    @MainActor func present(_ reason: PlansReason, onPro: PlansContinuation? = nil, onFree: PlansContinuation? = nil) {
        presenter(reason, onPro: onPro, onFree: onFree)
    }

    /// Starhop Pro now (true with no store, as in previews).
    @MainActor var isPro: Bool {
        pro?.isPro ?? true
    }

    /// The free plan applied to the library as it is now. In the sample sky, its own counts count against
    /// nothing (`SampleSky.allowance`).
    @MainActor var allowance: PlanAllowance {
        guard let pro, let library else { return PlanAllowance(isPro: true, transitionCount: 0, setCount: 0) }
        if library.isSample { return SampleSky.allowance(isPro: pro.isPro) }
        return PlanAllowance(isPro: pro.isPro, transitionCount: library.transitions.count, setCount: library.setlists.count)
    }

    /// True when the free plan allows `use`. Otherwise the plans sheet comes up with the reason, `onPro`
    /// runs if it closes with Pro on, and it's false. In the sample sky, `SampleSkyGate` decides first: Booth
    /// and Find a Path for everyone (`SampleSky.unlocksProFeatures`), no limits, and never an export or sync.
    @MainActor func callAsFunction(_ use: PlanUse, onPro: PlansContinuation? = nil) -> Bool {
        if library?.isSample == true {
            switch SampleSkyGate.of(use, unlocksProFeatures: SampleSky.unlocksProFeatures) {
            case .allowed: return true
            case .notInSample: return false
            case .freePlan: break
            }
        }
        guard let reason = allowance.check(use) else { return true }
        present(reason, onPro: onPro)
        return false
    }

    /// A transition from `from` to `to`: allowed when the pair is already saved (it only opens), else as a
    /// new one.
    @MainActor func allowsTransition(from: String, to: String, kind: TransitionKind = .transition, onPro: PlansContinuation? = nil) -> Bool {
        if library?.transition(TransitionID.make(from: from, to: to, kind: kind)) != nil { return true }
        return self(.newTransition, onPro: onPro)
    }
}

extension EnvironmentValues {
    /// Puts the plans sheet up, saying why, over whatever is open in the window.
    @Entry var presentPlans = PresentPlansAction { _, _, _ in }
    /// Asks the free plan at an entry point, presenting the plans sheet when it says no.
    @Entry var proGate = ProGate.allowAll
    /// The window's presenter, which the sheets' own presenters join while they're open.
    @Entry var plansRoot: PlansSlot? = nil
}

extension AppModel {
    /// The window's gate, for the menus and links that aren't in a view: true when `use` is allowed;
    /// otherwise the window's plans sheet comes up with the reason, and it's false.
    func allows(_ use: PlanUse, onPro: PlansContinuation? = nil) -> Bool {
        proGate(use, onPro: onPro)
    }

    /// Puts the plans sheet up in this window, over any sheet that's open, as `presentPlans` does from a view.
    func presentPlans(_ reason: PlansReason, onPro: PlansContinuation? = nil) {
        plans.topmost.present(reason, onPro: onPro)
    }
}

/// The window's plans sheet and everything that hangs off Starhop Pro there: `presentPlans` and `proGate` for
/// every view in it, Redeem Code (`AppModel.isRedeemCodePresented`), and once a launch, the note to a lifetime
/// owner whose subscription still renews. `RootView` puts it outside the other hosts, so their sheets inherit
/// it; each sheet that can gate adds its own presenter (`presentsPlans()`).
struct PlansHost: ViewModifier {
    @Environment(AppModel.self) private var app
    @Environment(ProStore.self) private var pro
    @Environment(\.openURL) private var openURL
    @State private var isNoteShown = false
    @State private var isManaging = false

    func body(content: Content) -> some View {
        @Bindable var app = app
        @Bindable var slot = app.plans
        let present = PresentPlansAction { [slot] reason, onPro, onFree in slot.topmost.present(reason, onPro: onPro, onFree: onFree) }
        content
            .environment(\.presentPlans, present)
            .environment(\.proGate, app.proGate)
            .environment(\.plansRoot, slot)
            .sheet(item: $slot.request, onDismiss: { slot.didDismiss(isPro: pro.isPro) }) { request in
                PlansSheet(reason: request.reason, continueFree: slot.continueFreeAction(for: request))
                    .readsProWhileOpen(pro)
            }
            .redeemOfferCode(isPresented: $app.isRedeemCodePresented, store: pro)
            // A lifetime owner still paying for a subscription: told once a launch, in one window, once no
            // plans sheet is up (the sheet says it itself).
            .onChange(of: pro.hasRedundantSubscription && slot.request == nil, initial: true) { _, show in
                guard show, !LifetimeNote.wasShown else { return }
                LifetimeNote.wasShown = true
                isNoteShown = true
            }
            .alert(Text(.plansLifetimeOwned), isPresented: $isNoteShown) {
                Button {
                    #if os(iOS)
                    isManaging = true
                    #else
                    openURL(ProStore.manageSubscriptionsURL)
                    #endif
                } label: {
                    Text(.proManageSubscriptions)
                }
                Button(role: .cancel) {} label: {
                    Text(.plansNotNow)
                }
            } message: {
                Text(.proLifetimeNoteMessage)
            }
            #if os(iOS)
            .manageSubscriptionsSheet(isPresented: $isManaging)
            #endif
            .onChange(of: isManaging) { _, managing in
                if !managing { Task { await pro.refresh() } }
            }
    }
}

/// The note to a lifetime owner whose subscription still renews: shown once a launch, whichever window or
/// sheet shows it first.
@MainActor
enum LifetimeNote {
    static var wasShown = false
}

/// A sheet's own plans presenter, so a plans sheet asked for while it's open comes up over it. It joins the
/// window's presenter (`plansRoot`) while it's open, so every gate in the window, the menus' too, presents
/// here. In a window with none (the Mac's Booth window and Settings) it's that window's.
private struct SheetPlansPresenter: ViewModifier {
    @Environment(ProStore.self) private var pro: ProStore?
    @Environment(LibraryModel.self) private var library: LibraryModel?
    @Environment(\.plansRoot) private var root
    @State private var slot = PlansSlot()

    func body(content: Content) -> some View {
        @Bindable var slot = slot
        let owner = root ?? slot
        let present = PresentPlansAction { reason, onPro, onFree in owner.topmost.present(reason, onPro: onPro, onFree: onFree) }
        content
            .environment(\.presentPlans, present)
            .environment(\.proGate, ProGate(pro: pro, library: library, present: present))
            .environment(\.plansRoot, owner)
            .sheet(item: $slot.request, onDismiss: { slot.didDismiss(isPro: pro?.isPro ?? false) }) { request in
                PlansSheet(reason: request.reason, continueFree: slot.continueFreeAction(for: request))
                    .readsProWhileOpen(pro)
            }
            .onAppear { root?.addSheet(slot) }
            .onDisappear { root?.removeSheet(slot) }
    }
}

/// While the plans sheet is up, Pro is read again whenever StoreKit says the group's subscription status or the
/// lifetime purchase changed. The sheet's Restore and Redeem Code run inside StoreKit's own view, with no result
/// handed back, and what they bring in isn't sure to come through `Transaction.updates`; without this a restore
/// that worked could leave the sheet up, still selling Pro, until the app next came to the front. The sheet
/// closes once Pro is on (`PlansSheet`).
private struct ReadsProWhileOpen: ViewModifier {
    let store: ProStore?

    func body(content: Content) -> some View {
        content
            .subscriptionStatusTask(for: ProStore.groupID) { _ in await store?.refresh() }
            .currentEntitlementTask(for: ProStore.lifetimeID) { _ in await store?.refresh() }
    }
}

extension View {
    /// Reads Pro again whenever StoreKit's status changes while this (the plans sheet) is up.
    fileprivate func readsProWhileOpen(_ store: ProStore?) -> some View {
        modifier(ReadsProWhileOpen(store: store))
    }

    /// Plans sheets asked for while this view is open come up over it: for the content of every sheet or
    /// cover with something in it that can gate (Jot, the Song Picker, Paste Notes, Find a Path, Booth and its
    /// sheets, the transition sheet).
    func presentsPlans() -> some View {
        modifier(SheetPlansPresenter())
    }

    /// Redeem Code: the App Store's offer code sheet (the student offer, club codes). The version with
    /// options on OS 27, the first one on OS 26. Pro is read again once it closes.
    @ViewBuilder
    func redeemOfferCode(isPresented: Binding<Bool>, store: ProStore) -> some View {
        if #available(iOS 27.0, macOS 27.0, *) {
            offerCodeRedemption(options: [], isPresented: isPresented) { _ in
                Task { await store.refresh() }
            }
        } else {
            offerCodeRedemption(isPresented: isPresented) { _ in
                Task { await store.refresh() }
            }
        }
    }
}
