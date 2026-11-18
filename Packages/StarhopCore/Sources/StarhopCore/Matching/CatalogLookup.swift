import Foundation

/// What looking up many catalog songs by ID came to: the songs found, and the IDs whose request failed.
///
/// A lookup asks in batches (MusicKit takes 100 IDs a request, the iTunes API answers at most 200 songs a
/// request and `ITunesClient` sends 150). One batch that fails never throws away what the others found
/// (2026-11-18: a 240-song playlist import lost every song's preview and art that way): its IDs land in
/// `failedIDs`, the next source can try them, and the rest stand.
public struct CatalogLookup: Sendable {
    /// The songs the catalog answered with, in the order it answered.
    public var found: [CatalogCandidate]
    /// IDs whose batch failed (no answer, a busy service, cancelled). Asked again, they may be found.
    public var failedIDs: [String]
    /// The last error a batch threw, for a caller that has to say why nothing came back.
    public var error: (any Error)?

    public init(found: [CatalogCandidate] = [], failedIDs: [String] = [], error: (any Error)? = nil) {
        self.found = found
        self.failedIDs = failedIDs
        self.error = error
    }

    /// The IDs of `asked` the catalog didn't answer with, failed ones included: what to try elsewhere.
    public func unanswered(of asked: [String]) -> [String] {
        let have = Set(found.map(\.appleMusicId))
        return asked.filter { !have.contains($0) }
    }

    /// True when every batch failed and nothing was found.
    public var didFail: Bool {
        found.isEmpty && !failedIDs.isEmpty
    }

    /// Looks `ids` up `batchSize` at a time through `fetch`, keeping every batch that answered. IDs that
    /// aren't catalog IDs (`SongID.isCatalogID`) are never sent: the iTunes API refuses a whole batch with
    /// HTTP 400 for one negative number, which is what a Mac library song's own ID can be. Repeats are asked
    /// once. A cancelled task stops asking; what's left counts as failed.
    nonisolated(nonsending) public static func collect(
        ids: [String],
        batchSize: Int,
        fetch: ([String]) async throws -> [CatalogCandidate],
        onFailure: (([String], any Error) -> Void)? = nil
    ) async -> CatalogLookup {
        var seen: Set<String> = []
        let asked = ids.filter { SongID.isCatalogID($0) && seen.insert($0).inserted }
        var lookup = CatalogLookup()
        let size = max(1, batchSize)
        for start in stride(from: 0, to: asked.count, by: size) {
            let batch = Array(asked[start..<min(start + size, asked.count)])
            if Task.isCancelled {
                lookup.failedIDs += batch
                lookup.error = CancellationError()
                continue
            }
            do {
                lookup.found += try await fetch(batch)
            } catch {
                lookup.failedIDs += batch
                lookup.error = error
                onFailure?(batch, error)
            }
        }
        return lookup
    }
}

extension SongID {
    /// True when `id` reads as an Apple Music catalog song ID: 1 to 12 ASCII digits. Catalog IDs today are
    /// ten digits at most. A Mac library song's own ID (MusicKit's device-local ID, a signed 64-bit number
    /// such as 2705067781991102266 or -1269548172834888142) isn't one, nor is an iPhone's "i.…" library ID.
    public static func isCatalogID(_ id: String) -> Bool {
        guard (1...12).contains(id.utf8.count) else { return false }
        return id.utf8.allSatisfy { (0x30...0x39).contains($0) } && id.utf8.contains { $0 != 0x30 }
    }
}
