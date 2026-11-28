import Foundation
import Testing
@testable import StarhopCore

@Suite("The free plan: 20 transitions, one set or chain, and what's Pro")
struct FreePlanTests {
    private static let day = Date(timeIntervalSince1970: 1_763_164_800)

    private static func transition(_ n: Int, kind: TransitionKind = .transition, status: TransitionStatus = .idea, deleted: Bool = false) -> Transition {
        Transition(from: "am:\(n)", to: "am:\(n + 1)", kind: kind, status: status, createdAt: day, deletedAt: deleted ? day : nil)
    }

    private static func set(_ id: String, kind: Setlist.Kind = .set, made offset: TimeInterval = 0, deleted: Bool = false) -> Setlist {
        Setlist(id: id, kind: kind, name: id, createdAt: day.addingTimeInterval(offset), deletedAt: deleted ? day : nil)
    }

    private static func free(_ transitions: Int, sets: Int = 0) -> PlanAllowance {
        PlanAllowance(isPro: false, transitionCount: transitions, setCount: sets)
    }

    @Test("The limits are Nick's: 20 transitions and one set or chain")
    func limits() {
        #expect(FreePlan.transitionLimit == 20)
        #expect(FreePlan.setLimit == 1)
    }

    // MARK: - Counting

    @Test("Every saved transition counts, ideas and mashups included; deleted ones don't")
    func counting() {
        var transitions = (0..<17).map { Self.transition($0) }
        transitions.append(Self.transition(100, kind: .mashup))
        transitions.append(Self.transition(200, status: .played))
        transitions.append(Self.transition(300, status: .heard))
        #expect(PlanAllowance.countedTransitions(transitions) == 20)
        transitions.append(Self.transition(400, deleted: true))
        #expect(PlanAllowance.countedTransitions(transitions) == 20, "a tombstone is gone, not counted")
        let allowance = PlanAllowance(isPro: false, transitions: transitions, setlists: [])
        #expect(allowance.transitionCount == 20)
        #expect(allowance.check(.newTransition) == .transitionLimit)
    }

    @Test("Sets and chains count together; a deleted one doesn't")
    func countingSets() {
        let sets = [Self.set("a"), Self.set("b", kind: .chain), Self.set("c", deleted: true)]
        #expect(PlanAllowance.countedSets(sets) == 2)
        #expect(PlanAllowance.countedSets([Self.set("c", kind: .chain)]) == 1)
    }

    // MARK: - Transitions

    @Test("A free library saves up to its 20th transition, then stops")
    func transitionLimit() {
        #expect(Self.free(0).check(.newTransition) == nil)
        #expect(Self.free(19).check(.newTransition) == nil, "the 20th is free")
        #expect(Self.free(20).check(.newTransition) == .transitionLimit, "the 21st isn't")
        #expect(Self.free(35).check(.newTransition) == .transitionLimit, "over the limit after an import: nothing new")
        #expect(Self.free(19).allows(.newTransition))
        #expect(!Self.free(20).allows(.newTransition))
    }

    @Test("A batch that would pass the limit is stopped whole, not cut short")
    func transitionBatches() {
        #expect(Self.free(15).check(.newTransitions(5)) == nil)
        #expect(Self.free(15).check(.newTransitions(6)) == .transitionLimit)
        #expect(Self.free(20).check(.newTransitions(0)) == nil, "saving nothing new is always fine")
        #expect(Self.free(20).check(.newTransitions(-1)) == nil)
    }

    @Test("Paste Notes comes in whole under the limit, as an import does, and stops at it")
    func pastedNotes() {
        #expect(Self.free(5).check(.pastedNotes(newTransitions: 40)) == nil, "under the limit, the whole paste comes in")
        #expect(Self.free(19).check(.pastedNotes(newTransitions: 3)) == nil)
        #expect(Self.free(20).check(.pastedNotes(newTransitions: 1)) == .transitionLimit, "at the limit, a paste can't add one")
        #expect(Self.free(60).check(.pastedNotes(newTransitions: 1)) == .transitionLimit)
        #expect(Self.free(60).check(.pastedNotes(newTransitions: 0)) == nil, "songs and ideas alone still come in")
    }

    @Test("How many are left, and when the library is over")
    func transitionsLeft() {
        #expect(Self.free(0).transitionsLeft == 20)
        #expect(Self.free(18).transitionsLeft == 2)
        #expect(Self.free(20).transitionsLeft == 0)
        #expect(Self.free(31).transitionsLeft == 0)
        #expect(!Self.free(20).isOverLimit, "at the limit isn't over it")
        #expect(Self.free(21).isOverLimit)
        #expect(Self.free(3, sets: 2).isOverLimit, "two sets is over too")
        #expect(!Self.free(3, sets: 1).isOverLimit)
    }

    // MARK: - Sets

    @Test("One set or chain is free; the second isn't")
    func setLimit() {
        #expect(Self.free(0, sets: 0).check(.newSet) == nil)
        #expect(Self.free(0, sets: 1).check(.newSet) == .setLimit)
        #expect(Self.free(0, sets: 4).check(.newSet) == .setLimit, "imported or lapsed with more: nothing new")
    }

    @Test("The free flow chart is on the first set made, and stays there as sets change")
    func flowChart() {
        let first = Self.set("b-first", made: 0)
        let later = Self.set("a-later", kind: .chain, made: 60)
        let gone = Self.set("0-gone", made: -60, deleted: true)
        let sets = [later, gone, first]
        #expect(PlanAllowance.freeFlowChartSetID(among: sets) == "b-first", "the oldest live set, whatever the list's order")
        let free = Self.free(3, sets: 2)
        #expect(free.showsFlowChart(for: "b-first", among: sets))
        #expect(!free.showsFlowChart(for: "a-later", among: sets))
        #expect(!free.showsFlowChart(for: "0-gone", among: sets))
        let pro = PlanAllowance(isPro: true, transitionCount: 3, setCount: 2)
        #expect(pro.showsFlowChart(for: "a-later", among: sets))
        // Two made in the same second: the ID breaks the tie, so the choice never flickers.
        let twin = Self.set("a-twin", made: 0)
        #expect(PlanAllowance.freeFlowChartSetID(among: [first, twin]) == "a-twin")
        #expect(PlanAllowance.freeFlowChartSetID(among: [Setlist]()) == nil)
    }

    // MARK: - Features

    @Test("Each Pro feature is closed on the free plan, with its own reason")
    func features() {
        let free = Self.free(0)
        #expect(free.check(.feature(.paths)) == .paths)
        #expect(free.check(.feature(.booth)) == .booth)
        #expect(free.check(.feature(.exports)) == .export)
        #expect(free.check(.feature(.setFlowChart)) == .flowChart)
        #expect(free.check(.feature(.sync)) == .sync)
        #expect(Set(ProFeature.allCases.map(PlanAllowance.reason(for:))).count == ProFeature.allCases.count, "no two features share a reason")
    }

    @Test("The Pro features are exactly the spec's list: nothing that's always free is one")
    func featureList() {
        #expect(Set(ProFeature.allCases) == [.paths, .booth, .exports, .setFlowChart, .sync])
        // Apple Music, BPM and key, the mix check, the map and the JSON backup aren't features to ask about.
        for word in ["appleMusic", "music", "playlist", "bpm", "key", "tapTempo", "mixCheck", "map", "backup", "json"] {
            #expect(ProFeature(rawValue: word) == nil, "\(word) is never gated")
        }
    }

    @Test("Pro allows everything, at any size")
    func pro() {
        let pro = PlanAllowance(isPro: true, transitionCount: 5_000, setCount: 300)
        let uses: [PlanUse] = [.newTransition, .newTransitions(50), .newSet, .pastedNotes(newTransitions: 900)]
            + ProFeature.allCases.map(PlanUse.feature)
        for use in uses {
            #expect(pro.check(use) == nil, "\(use)")
        }
        #expect(!pro.isOverLimit)
        #expect(pro.transitionsLeft == nil)
    }

    // MARK: - Imports

    @Test("An import that takes a free library over the limit offers to keep all of them")
    func bigImport() {
        #expect(PlanAllowance.afterImport(isPro: false, transitionsBefore: 4, transitionsAfter: 46) == .bigImport(transitions: 46))
        #expect(PlanAllowance.afterImport(isPro: false, transitionsBefore: 25, transitionsAfter: 30) == .bigImport(transitions: 30),
                "already over, and more came in")
        #expect(PlanAllowance.afterImport(isPro: false, transitionsBefore: 4, transitionsAfter: 20) == nil, "20 is still free")
        #expect(PlanAllowance.afterImport(isPro: false, transitionsBefore: 30, transitionsAfter: 30) == nil, "nothing new came in")
        #expect(PlanAllowance.afterImport(isPro: true, transitionsBefore: 4, transitionsAfter: 400) == nil)
    }

    @Test("Negative counts read as none")
    func clamped() {
        let odd = PlanAllowance(isPro: false, transitionCount: -3, setCount: -1)
        #expect(odd.transitionCount == 0)
        #expect(odd.setCount == 0)
        #expect(odd.check(.newSet) == nil)
    }
}
