import Testing
@testable import StarhopCore

@Suite("Share card details")
struct ShareCardDetailsTests {
    @Test func pathUsesTheEndpointTemposInRunningOrder() {
        #expect(ShareCardDetails(isPath: true, tempos: [127, 126, 125, 124, 124]).summary == .path(4, first: 127, last: 124))
        #expect(ShareCardDetails(isPath: true, tempos: [127, nil, 125, 124, 124]).summary == .mixes(4))
    }

    @Test func setUsesARangeOneTempoOrTheCountAlone() {
        #expect(ShareCardDetails(isPath: false, tempos: [124, 130, 115]).summary == .setRange(3, low: 115, high: 130))
        #expect(ShareCardDetails(isPath: false, tempos: [124, 124]).summary == .setTempo(2, bpm: 124))
        #expect(ShareCardDetails(isPath: false, tempos: [124, nil]).summary == .songs(2))
        #expect(ShareCardDetails(isPath: false, tempos: [nil, nil]).summary == .songs(2))
    }

    @Test func longSetKeepsElevenSongsAndOneOverflowRow() {
        let twelve = ShareCardDetails(isPath: false, tempos: Array(repeating: nil, count: 12))
        #expect(twelve.listedCount == 12)
        #expect(twelve.remainingCount == 0)
        let twenty = ShareCardDetails(isPath: false, tempos: Array(repeating: nil, count: 20))
        #expect(twenty.listedCount == 11)
        #expect(twenty.remainingCount == 9)
    }

    @Test func storeLinkFallsBackToThePlainAppPage() {
        #expect(ShareCardDetails.storeLink(providerToken: "").absoluteString == "https://apps.apple.com/app/id6835251078")
        #expect(ShareCardDetails.storeLink(providerToken: "12345").absoluteString == "https://apps.apple.com/app/apple-store/id6835251078?pt=12345&ct=sharecard&mt=8")
    }
}
