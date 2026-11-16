import StarhopCore
import Testing
@testable import StarhopSources

@Suite("Sources scaffold")
struct StarhopSourcesTests {
    @Test("v1 readers write DJ software or tag values, never the user's tier")
    func readerTiers() {
        #expect(!StarhopSources.v1ReaderValueSources.isEmpty)
        for source in StarhopSources.v1ReaderValueSources {
            #expect(source != .user)
            #expect([1, 3].contains(source.tier), "\(source) is tier \(source.tier)")
        }
    }
}
