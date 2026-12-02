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

    @Test func songsPastTheListAreCountedWithNoArray() {
        let link = ShareCardDetails(isPath: false, tempos: [124, 124], more: 3)
        #expect(link.summary == .songs(5))
        #expect(link.listedCount == 5)
        let path = ShareCardDetails(isPath: true, tempos: Array(repeating: 124, count: 100), more: 10_000)
        #expect(path.summary == .mixes(10_099))
        #expect(path.remainingCount == 10_089)
        // Whatever a caller hands it, a count never traps.
        #expect(ShareCardDetails(isPath: false, tempos: [124], more: .max).summary == .songs(.max))
        #expect(ShareCardDetails(isPath: false, tempos: [124], more: -5).summary == .setTempo(1, bpm: 124))
    }

    @Test func storeLinkFallsBackToThePlainAppPage() {
        #expect(ShareCardDetails.storeLink(providerToken: "").absoluteString == "https://apps.apple.com/app/id6835251078")
        #expect(ShareCardDetails.storeLink(providerToken: "12345").absoluteString == "https://apps.apple.com/app/apple-store/id6835251078?pt=12345&ct=sharecard&mt=8")
    }
}
