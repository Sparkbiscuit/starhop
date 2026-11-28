import Foundation

/// The free plan and what Starhop Pro adds (docs/spec/product.md, Free and Pro; docs/spec/monetization.md,
/// Gating). Plain values, so the rules are tested here and the app only asks.
///
/// **Free:** 20 transitions and one set or chain. **Pro** adds unlimited transitions, sets and chains, and
/// each `ProFeature`.
///
/// **Never gated**, by App Review 4.5.2 and the spec, so none of it is a `ProFeature` and nothing here is
/// asked about it: every Apple Music feature (search, import, previews, full songs, playlist export); BPM
/// and key with corrections and Tap Tempo; the mix check; the map; the JSON backup and its export; and
/// viewing, playing, editing, rating and deleting whatever is already in the library.
///
/// **Over the limit or lapsed:** everything stays visible, playable, editable and deletable; nothing new can
/// be added (`PlanAllowance.check`) until the library is back under the limit or on Pro. The app gates at
/// each entry point, never in the store, so imports, sync from another device and undo always pass.
public enum FreePlan {
    /// Every saved transition counts, ideas and mashups included (`PlanAllowance.countedTransitions`).
    public static let transitionLimit = 20
    /// Sets and chains together.
    public static let setLimit = 1
}

/// What Starhop Pro adds besides unlimited transitions and sets. Each is gated where it starts in the app.
public enum ProFeature: String, CaseIterable, Sendable, Hashable {
    /// Find a Path: routes from a song to a request.
    case paths
    /// Booth mode.
    case booth
    /// The set sheet, CSV, M3U8 and rekordbox XML exports. Not the JSON backup, and not the Apple Music
    /// playlist: both are always free.
    case exports
    /// The energy, BPM and key flow chart on a set or chain's page, beyond the one set the free plan shows
    /// it for (`PlanAllowance.showsFlowChart`).
    case setFlowChart
    /// iCloud sync between devices. It pauses when Pro lapses, and changes wait on the device.
    case sync
}

/// Something a person is about to do that the free plan may not allow.
public enum PlanUse: Sendable, Hashable {
    /// Saving `count` transitions that aren't in the library yet: Jot, Add Next and Add Before, Save
    /// Transition on a set page, Booth's saves, a path's hops.
    case newTransitions(Int)
    /// A new set or chain: New Set, New Chain, Duplicate, Add to Set ▸ New Set, a night or a path saved as one.
    case newSet
    /// Paste Notes' save, which brings `newTransitions` with it. It's how notes come in, so while the
    /// library is under the limit the whole paste comes in, as an import does (then `PlanAllowance.afterImport`
    /// may offer to keep them all); once it's at the limit, a paste that adds transitions is stopped.
    case pastedNotes(newTransitions: Int)
    case feature(ProFeature)

    public static let newTransition = PlanUse.newTransitions(1)
}

/// The free plan's rules applied to one library: what can be added, and what's Pro. Make one when asking;
/// it's a few integers.
public struct PlanAllowance: Sendable, Hashable {
    public let isPro: Bool
    /// Live transitions (`countedTransitions`).
    public let transitionCount: Int
    /// Live sets and chains (`countedSets`).
    public let setCount: Int

    public init(isPro: Bool, transitionCount: Int, setCount: Int) {
        self.isPro = isPro
        self.transitionCount = max(transitionCount, 0)
        self.setCount = max(setCount, 0)
    }

    public init(isPro: Bool, transitions: some Sequence<Transition>, setlists: some Sequence<Setlist>) {
        self.init(isPro: isPro, transitionCount: Self.countedTransitions(transitions), setCount: Self.countedSets(setlists))
    }

    /// The transitions that count toward the free 20: every saved one that isn't deleted, ideas and mashups
    /// included. History suggestions from djay or rekordbox aren't transitions until the person keeps them
    /// (`DjayHistory` only suggests), so an unconfirmed one never reaches this.
    public static func countedTransitions(_ transitions: some Sequence<Transition>) -> Int {
        transitions.reduce(0) { $0 + ($1.deletedAt == nil ? 1 : 0) }
    }

    /// Sets and chains that aren't deleted; both kinds count toward the one.
    public static func countedSets(_ setlists: some Sequence<Setlist>) -> Int {
        setlists.reduce(0) { $0 + ($1.deletedAt == nil ? 1 : 0) }
    }

    /// Nil when the plan allows `use`; otherwise why not, for the plans sheet.
    public func check(_ use: PlanUse) -> PlansReason? {
        if isPro { return nil }
        switch use {
        case let .newTransitions(count):
            return count <= 0 || transitionCount + count <= FreePlan.transitionLimit ? nil : .transitionLimit
        case .newSet:
            return setCount < FreePlan.setLimit ? nil : .setLimit
        case let .pastedNotes(count):
            return count <= 0 || transitionCount < FreePlan.transitionLimit ? nil : .transitionLimit
        case let .feature(feature):
            return Self.reason(for: feature)
        }
    }

    /// Whether the plan allows `use`.
    public func allows(_ use: PlanUse) -> Bool {
        check(use) == nil
    }

    /// The plans sheet's reason for a feature the free plan doesn't have.
    public static func reason(for feature: ProFeature) -> PlansReason {
        switch feature {
        case .paths: .paths
        case .booth: .booth
        case .exports: .export
        // Only a library with more than one set meets this (an import, or Pro that lapsed), so it has no
        // headline of its own: the plans sheet says what Pro is, as from a menu.
        case .setFlowChart: .upgrade
        case .sync: .sync
        }
    }

    /// More transitions or sets than the free plan holds: after an import, or once Pro lapsed. Nothing is
    /// locked; nothing new can be added.
    public var isOverLimit: Bool {
        !isPro && (transitionCount > FreePlan.transitionLimit || setCount > FreePlan.setLimit)
    }

    /// How many more transitions can be saved, or nil on Pro.
    public var transitionsLeft: Int? {
        isPro ? nil : max(FreePlan.transitionLimit - transitionCount, 0)
    }

    /// Whether a set's page shows its flow chart: every set on Pro; on the free plan, the one set
    /// (`freeFlowChartSetID`), so a library with more (an import, or lapsed Pro) keeps the chart on its first.
    public func showsFlowChart(for setID: String, among setlists: some Sequence<Setlist>) -> Bool {
        isPro || Self.freeFlowChartSetID(among: setlists) == setID
    }

    /// The set whose flow chart the free plan shows: the first one made (the oldest, then by ID), so the
    /// choice holds still as sets are added, edited or reordered.
    public static func freeFlowChartSetID(among setlists: some Sequence<Setlist>) -> String? {
        setlists.lazy.filter { $0.deletedAt == nil }.min { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }?.id
    }

    /// After an import into a free library: `.bigImport` with the library's transitions when the import
    /// added some and the library is now over the free limit, so the plans sheet leads with "Keep all N
    /// transitions". Nil on Pro, and when the import added none or the library is still under.
    public static func afterImport(isPro: Bool, transitionsBefore: Int, transitionsAfter: Int) -> PlansReason? {
        guard !isPro, transitionsAfter > transitionsBefore, transitionsAfter > FreePlan.transitionLimit else { return nil }
        return .bigImport(transitions: transitionsAfter)
    }
}

/// Why the plans sheet is up: what the person was doing, so it can lead with that (docs/design/plans-screen.md,
/// Headlines).
public enum PlansReason: Sendable, Hashable {
    /// The end of onboarding, after the map appears, with Continue Free.
    case onboarding
    /// The 21st transition (Jot, Add Next, Save Transition, Paste Notes at the limit).
    case transitionLimit
    /// A second set or chain.
    case setLimit
    /// Find a Path.
    case paths
    case booth
    /// The set sheet, CSV, M3U8 or rekordbox XML.
    case export
    /// Turning on iCloud sync (the sync status line's See Plans).
    case sync
    /// An import that brought the library over the limit: "Keep all N transitions", N the library's count.
    case bigImport(transitions: Int)
    /// Asked for rather than stopped: Starhop Pro… in the Mac's app menu or the Library's More menu, and a
    /// set's flow chart beyond the one set. Onboarding's words, with the system close rather than Continue Free.
    case upgrade
}
