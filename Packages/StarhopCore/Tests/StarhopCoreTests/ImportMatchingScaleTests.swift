import Foundation
import Testing
@testable import StarhopCore

/// A big import matched against a slow, rate-limited catalog (the Nick pass: a folder of 150 music files sat
/// at "Matching 0 of 150" with Import greyed). The stand-in is the real `ITunesClient` and `RequestThrottle`,
/// scaled down a hundredfold (a burst of 12, a request every 31 ms instead of every 3.1 s), over a network
/// that takes its time to answer and, on request, never does.
@Suite("Matching a big import: slow and rate-limited, 150 rows")
struct ImportMatchingScaleTests {
    /// Stands in for the public iTunes API.
    private final class SlowNetwork: @unchecked Sendable {
        private let lock = NSLock()
        private(set) var requests = 0
        let latency: Duration
        /// Searches whose term contains any of these never get an answer.
        let hangs: [String]

        init(latency: Duration = .milliseconds(40), hangs: [String] = []) {
            self.latency = latency
            self.hangs = hangs
        }

        var count: Int { lock.withLock { requests } }

        var fetch: ITunesClient.Fetch {
            { [self] url in
                lock.withLock { requests += 1 }
                if hangs.contains(where: { url.absoluteString.contains($0) }) {
                    // Never answers, and never looks at cancellation, as a blocking call or a lost
                    // connection doesn't.
                    await withCheckedContinuation { (_: CheckedContinuation<Void, Never>) in }
                }
                try await Task.sleep(for: latency)
                let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
                return (Data(#"{ "resultCount": 0, "results": [] }"#.utf8), response)
            }
        }
    }

    private func catalog(_ network: SlowNetwork) -> ITunesClient {
        ITunesClient(
            throttle: RequestThrottle(burst: 12, refillEvery: .milliseconds(31)),
            cooldownStep: .milliseconds(50), badAnswerCooldown: .milliseconds(50), fetch: network.fetch
        )
    }

    /// 150 files' tracks as an import makes their references: "Title Artist", with both as hints.
    private func references(_ count: Int = 150) -> [ParsedNotes.Reference] {
        (1...count).map { n in
            let title = "Crate Track \(String(format: "%03d", n))", artist = "Crate Artist \(n)"
            return ParsedNotes.Reference(
                id: "f\(n)", raw: "\(title) - \(artist)", query: "\(title) \(artist)", titleHint: title, artistHint: artist,
                note: 0, line: n
            )
        }
    }

    private final class Reports: @unchecked Sendable {
        private let lock = NSLock()
        private var times: [Duration] = []
        private var indexes: [Int] = []
        private var failed = 0
        let clock = ContinuousClock()
        let start: ContinuousClock.Instant

        init() { start = clock.now }

        func add(_ index: Int, _ resolution: CatalogResolution) {
            lock.withLock {
                times.append(clock.now - start)
                indexes.append(index)
                if resolution.didFail { failed += 1 }
            }
        }

        var count: Int { lock.withLock { times.count } }
        var didFail: Int { lock.withLock { failed } }
        var first: Duration? { lock.withLock { times.first } }
        var all: [Duration] { lock.withLock { times } }
        var seen: Set<Int> { lock.withLock { Set(indexes) } }
    }

    @Test("150 rows against a slow, rate-limited catalog: the first answers at once and the count moves all the way")
    func countMoves() async {
        let network = SlowNetwork()
        let reports = Reports()
        await CatalogResolver(source: catalog(network)).resolve(references(), concurrency: 3) { index, resolution in
            reports.add(index, resolution)
        }
        #expect(reports.count == 150)
        #expect(reports.seen == Set(0..<150))
        // The first answers come near the start, not at the end; and it keeps moving, with no wait between
        // one answer and the next that is a large part of the run. Judged against the run itself, so a busy
        // machine (the whole suite, other builds) slows both and doesn't fail it; a count held back until
        // the end would put the first answer and the one long wait at the run's whole length.
        let times = reports.all.sorted()
        let total = times.last ?? .zero
        let first = reports.first ?? .seconds(99)
        #expect(first < max(.seconds(2), total / 4), "first answer after \(first) of \(total)")
        let longestGap = zip(times, times.dropFirst()).map { $1 - $0 }.max() ?? .zero
        #expect(longestGap < max(.seconds(2), total / 3), "the longest wait between answers was \(longestGap) of \(total)")
        // The artist fallback can ask up to five times a track; the number asked is what the limiter paces.
        #expect(network.count <= 150 * 5)
    }

    @Test("Left out, the artist fallback is one request a row: a batch is paced by rows, not by what each row tries")
    func bulkAsksOnce() async {
        let network = SlowNetwork()
        let reports = Reports()
        await CatalogResolver(source: catalog(network)).resolve(references(), artistFallback: false) { index, resolution in
            reports.add(index, resolution)
        }
        #expect(reports.count == 150)
        #expect(network.count == 150)
    }

    @Test("Requests that never answer don't hold the queue: each lookup is given up on at its time limit")
    func hungLookupsAreGivenUpOn() async {
        // Every third row's search never gets an answer, and there are enough of them to hold all three at a
        // time. Without a limit on each lookup the first three would hold the whole batch for good.
        let hung = (1...60).filter { $0 % 3 == 1 }.map { "Crate%20Track%20" + String(format: "%03d", $0) }
        let network = SlowNetwork(hangs: hung)
        let reports = Reports()
        let clock = ContinuousClock()
        let started = clock.now
        await CatalogResolver(source: catalog(network)).resolve(
            references(60), timeLimit: .milliseconds(300), artistFallback: false
        ) { index, resolution in
            reports.add(index, resolution)
        }
        #expect(reports.count == 60)
        #expect(reports.seen == Set(0..<60))
        // The hung ones are reported as failed, the rest are answered.
        #expect(reports.didFail == 20)
        // 20 hung lookups at 300 ms, three at a time, and the rest at the limiter's pace: seconds, not forever.
        #expect(clock.now - started < .seconds(60), "took \(clock.now - started)")
    }

    @Test("A busy service stops the batch after a few failures in a row, and the rest are left to the caller")
    func busyServiceStopsTheBatch() async {
        // Every request is refused (HTTP 429): each lookup waits out the whole cooldown ladder before it fails.
        let refusing = ITunesClient(
            throttle: RequestThrottle(burst: 12, refillEvery: .milliseconds(5)),
            cooldownStep: .milliseconds(20), badAnswerCooldown: .milliseconds(20),
            fetch: { url in (Data(), HTTPURLResponse(url: url, statusCode: 429, httpVersion: nil, headerFields: nil)!) }
        )
        let reports = Reports()
        await CatalogResolver(source: refusing).resolve(references(), stopAfterFailures: 6, artistFallback: false) { index, resolution in
            reports.add(index, resolution)
        }
        // Six failed, plus the ones in flight when the sixth did (two more at most): not 150.
        #expect(reports.count >= 6)
        #expect(reports.count <= 6 + 2)
        #expect(reports.didFail == reports.count)
    }

    @Test("An answer in between resets the count of failures")
    func successResetsTheStreak() async {
        let flaky = ITunesClient(
            throttle: RequestThrottle(burst: 12, refillEvery: .milliseconds(5)),
            cooldownStep: .milliseconds(1), badAnswerCooldown: .milliseconds(1),
            fetch: { url in
                // Every second row's search is refused; the others are answered with nothing. The row's number
                // is in the search term ("Crate Track 007 Crate Artist 7").
                let text = url.absoluteString.replacingOccurrences(of: "%20", with: " ")
                let number = text.range(of: "Crate Track ").flatMap { Int(text[$0.upperBound...].prefix(3)) }
                let refused = number.map { $0 % 2 == 0 } == true
                let body = Data(#"{ "resultCount": 0, "results": [] }"#.utf8)
                return (refused ? Data() : body, HTTPURLResponse(url: url, statusCode: refused ? 429 : 200, httpVersion: nil, headerFields: nil)!)
            }
        )
        let reports = Reports()
        await CatalogResolver(source: flaky).resolve(references(40), concurrency: 1, stopAfterFailures: 3, artistFallback: false) { index, resolution in
            reports.add(index, resolution)
        }
        // Failures never come three in a row, so every row is asked.
        #expect(reports.count == 40)
    }
}
