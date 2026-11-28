import Foundation
import Testing
@testable import StarhopCore

@Suite("BoothFold: the hinge and the fold decide the tabletop, the book or today's Booth")
struct BoothFoldTests {
    /// The Duo's inner screen with the fold across it (669 by 951, the fold halfway down).
    static let upright = MapSize(width: 669, height: 951)
    static let across = BoothFold.Line.across(y: 475.5)
    /// Turned a quarter: the fold runs down the window.
    static let sideways = MapSize(width: 951, height: 669)
    static let down = BoothFold.Line.down(x: 475.5)

    static func half(_ degrees: Double) -> BoothFold.Hinge {
        BoothFold.Hinge(status: .partiallyOpen, degrees: degrees)
    }

    @Test("Half open at 110° with the fold across the window is the tabletop, the band 6pt each side of the fold")
    func tabletop() {
        let posture = BoothFold.posture(hinge: Self.half(110), line: Self.across, window: Self.upright)
        #expect(posture == .tabletop(fold: MapRect(x: 0, y: 469.5, width: 669, height: 12)))
        #expect(posture.isTabletop)
    }

    @Test("Half open with the fold down the window is the book")
    func book() {
        let posture = BoothFold.posture(hinge: Self.half(110), line: Self.down, window: Self.sideways)
        #expect(posture == .book(fold: MapRect(x: 469.5, y: 0, width: 12, height: 669)))
        #expect(!posture.isTabletop)
    }

    @Test("60° and 150° are in; just past either end is today's Booth", arguments: [
        (59.9, false), (60.0, true), (90.0, true), (150.0, true), (150.1, false), (0.0, false), (180.0, false),
    ])
    func angles(degrees: Double, isTabletop: Bool) {
        let posture = BoothFold.posture(hinge: Self.half(degrees), line: Self.across, window: Self.upright)
        #expect(posture.isTabletop == isTabletop)
    }

    @Test("Closed, open flat and unknown are today's Booth, whatever the angle reads", arguments: [
        BoothFold.Hinge.Status.closed, .fullyOpen, .unknown,
    ])
    func notHalfOpen(status: BoothFold.Hinge.Status) {
        let hinge = BoothFold.Hinge(status: status, degrees: 110)
        #expect(BoothFold.posture(hinge: hinge, line: Self.across, window: Self.upright) == .flat)
    }

    @Test("No hinge (an iPhone, an iPad, an older iOS) or no fold on this window is today's Booth")
    func noHinge() {
        #expect(BoothFold.posture(hinge: nil, line: Self.across, window: Self.upright) == .flat)
        #expect(BoothFold.posture(hinge: Self.half(110), line: nil, window: Self.upright) == .flat)
        #expect(BoothFold.posture(hinge: Self.half(110), line: Self.across, window: MapSize(width: 0, height: 0)) == .flat)
    }

    @Test("A fold that misses the window, or leaves a sliver on one side, is today's Booth")
    func foldOffTheWindow() {
        for y in [-40.0, 60, 900, 1200] {
            #expect(BoothFold.posture(hinge: Self.half(110), line: .across(y: y), window: Self.upright) == .flat)
        }
        for x in [-10.0, 100, 860] {
            #expect(BoothFold.posture(hinge: Self.half(110), line: .down(x: x), window: Self.sideways) == .flat)
        }
    }

    @Test("The angle reads from UIHinge's radians")
    func radians() {
        let hinge = BoothFold.Hinge(status: .partiallyOpen, radians: .pi * 110 / 180)
        #expect(abs(hinge.degrees - 110) < 0.0001)
    }

    @Test("The tabletop's parts: standing above the band, flat below it; Now 52% and Up Next 48%; the options 62% and the controls 38%")
    func tabletopParts() throws {
        guard case .tabletop(let fold) = BoothFold.posture(hinge: Self.half(110), line: Self.across, window: Self.upright) else {
            Issue.record("not the tabletop")
            return
        }
        let parts = BoothFold.Tabletop(window: Self.upright, fold: fold)
        #expect(parts.standing == MapRect(x: 0, y: 0, width: 669, height: 469.5))
        #expect(parts.flat == MapRect(x: 0, y: 481.5, width: 669, height: 469.5))
        #expect(parts.now.width == 348)
        #expect(parts.upNext == MapRect(x: 348, y: 0, width: 321, height: 469.5))
        #expect(parts.options.width == 415)
        #expect(parts.controls == MapRect(x: 415, y: 481.5, width: 254, height: 469.5))
        // Nothing reaches into the band.
        #expect(!parts.standing.overlaps(fold))
        #expect(!parts.flat.overlaps(fold))
    }

    @Test("The book's columns meet the band, not 55%")
    func bookColumns() {
        guard case .book(let fold) = BoothFold.posture(hinge: Self.half(110), line: Self.down, window: Self.sideways) else {
            Issue.record("not the book")
            return
        }
        let columns = BoothFold.bookColumns(window: Self.sideways, fold: fold)
        #expect(columns.leading == 469.5)
        #expect(columns.trailing == 469.5)
    }
}
