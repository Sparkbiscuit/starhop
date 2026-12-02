#if DEBUG
import Testing
@testable import StarhopCore

struct TakeTimingTests {
    @Test func leadAndFlashAt120BPM() throws {
        let timing = try #require(TakeTiming(bpm: 120))
        #expect(timing.seconds(at: -2) == 2)
        #expect(timing.seconds(at: 0) == 3)
        #expect(timing.seconds(at: 0.25) == 3.125)
        #expect(timing.seconds(at: 8) == 7)
    }

    @Test func customLeadAnd124BPM() throws {
        let timing = try #require(TakeTiming(bpm: 124, lead: 4))
        #expect(timing.seconds(at: 0) == 4)
        #expect(abs(timing.seconds(at: -2) - (4 - 120.0 / 124)) < 0.000_001)
        #expect(abs(timing.seconds(at: 4) - (4 + 240.0 / 124)) < 0.000_001)
        #expect(TakeTiming(bpm: 120, lead: 1)?.seconds(at: -2) == 0)
    }

    @Test func invalidTiming() {
        #expect(TakeTiming(bpm: 0) == nil)
        #expect(TakeTiming(bpm: -.infinity) == nil)
        #expect(TakeTiming(bpm: .nan) == nil)
        #expect(TakeTiming(bpm: 124, lead: .infinity) == nil)
        #expect(TakeTiming(bpm: 120, lead: 0.5) == nil)
    }

    private enum Action: String { case type, rate, hold }

    @Test func scriptPreservesFractionalBeatsAndOrder() throws {
        let cues = try #require(TakeCue.parse("0: type\n 0.25 : type\n4: rate\n4: hold", action: Action.init))
        #expect(cues.map(\.beat) == [0, 0.25, 4, 4])
        #expect(cues.map(\.action) == [.type, .type, .rate, .hold])
    }

    @Test(arguments: ["", "type", "0: unknown", "nan: type", "inf: type", "-1: type", "4: rate\n0: type"])
    func rejectsMalformedScripts(_ script: String) {
        #expect(TakeCue.parse(script, action: Action.init) == nil)
    }
}
#endif
