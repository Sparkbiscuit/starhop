import Foundation
import Testing
@testable import StarhopCore

@Suite("Transition IDs")
struct TransitionIDTests {
    @Test("Matches shasum over \"from|to|kind\"")
    func matchesShell() {
        // printf '%s' 'am:1|am:2|transition' | shasum -a 256
        //   e27f621b7354603edc377bcca63ef6d9dd896ffbbe7af15be86015e746dd47c1
        #expect(TransitionID.make(from: "am:1", to: "am:2", kind: .transition) == "tr:e27f621b7354603e")
    }

    @Test("A transition has a direction")
    func directed() {
        // printf '%s' 'am:2|am:1|transition' | shasum -a 256
        #expect(TransitionID.make(from: "am:2", to: "am:1", kind: .transition) == "tr:8c0e9cd4c1b7d73e")
    }

    @Test("A mashup sorts its pair, so both orders give one ID")
    func mashupSorted() {
        // printf '%s' 'am:1|am:2|mashup' | shasum -a 256
        let forward = TransitionID.make(from: "am:1", to: "am:2", kind: .mashup)
        let backward = TransitionID.make(from: "am:2", to: "am:1", kind: .mashup)
        #expect(forward == "tr:cac72da63da2d9ed")
        #expect(backward == forward)
    }

    @Test("Mixed ID schemes hash as plain text")
    func mixedSchemes() {
        // printf '%s' 'isrc:USRC17607839|am:1440857781|transition' | shasum -a 256
        let id = TransitionID.make(from: "isrc:USRC17607839", to: "am:1440857781", kind: .transition)
        #expect(id == "tr:29a31fde05dffed1")
    }

    @Test("The kind is part of the ID")
    func kindMatters() {
        #expect(TransitionID.make(from: "am:1", to: "am:2", kind: .transition)
            != TransitionID.make(from: "am:1", to: "am:2", kind: .mashup))
    }

    @Test("Shape: tr: plus 16 lowercase hex characters")
    func shape() {
        let id = TransitionID.make(from: SongID.local(), to: SongID.local(), kind: .transition)
        #expect(id.hasPrefix("tr:"))
        let hex = id.dropFirst(3)
        #expect(hex.count == 16)
        #expect(hex.allSatisfy { "0123456789abcdef".contains($0) })
    }

    @Test("A new Transition takes the derived ID")
    func transitionUsesIt() {
        let transition = Transition(from: "am:2", to: "am:1", kind: .mashup)
        #expect(transition.id == "tr:cac72da63da2d9ed")
        #expect(transition.from == "am:2")
        #expect(transition.to == "am:1")
    }
}
