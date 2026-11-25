#if DEBUG
import Foundation
import StarhopCore

/// `-StarhopSlowCatalog <ms>`: a catalog that takes `delay` over every request and allows a few at once and
/// then one every `delay`, as the public iTunes search does (about 20 a minute), and never has the song: every
/// row of an import comes back "New song". For the UI test of a 150-file folder (UITests/FileImportTests),
/// which must not wait for matching to press Import.
struct SlowCatalog: CatalogSource {
    let delay: Duration
    private let throttle: RequestThrottle

    init(delay: Duration) {
        self.delay = delay
        throttle = RequestThrottle(burst: 3, refillEvery: delay)
    }

    func search(_ term: String, limit: Int) async throws -> [CatalogCandidate] {
        try await throttle.acquire()
        try await Task.sleep(for: delay)
        return []
    }

    func songs(isrc: String) async throws -> [CatalogCandidate] {
        try await throttle.acquire()
        try await Task.sleep(for: delay)
        return []
    }

    func songs(byArtist phrase: String) async throws -> [CatalogCandidate] {
        try await throttle.acquire()
        try await Task.sleep(for: delay)
        return []
    }
}
#endif
