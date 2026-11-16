import StarhopCore
import Testing
@testable import StarhopAnalysis

@Suite("Analysis scaffold")
struct StarhopAnalysisTests {
    @Test("A full track outranks a preview, and neither outranks the user's DJ software")
    func valueSources() {
        let fullTrack = StarhopAnalysis.valueSource(fullTrack: true)
        let preview = StarhopAnalysis.valueSource(fullTrack: false)
        #expect(fullTrack == .fullTrackAnalysis)
        #expect(preview == .previewEstimate)
        #expect(fullTrack.tier < preview.tier)
        #expect(fullTrack.tier > ValueSource.djay.tier)
    }
}
