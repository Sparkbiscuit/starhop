import Foundation
import Testing
@testable import StarhopCore

private let oneSong = Data("""
{ "results": [ { "wrapperType": "track", "kind": "song", "trackId": 1, "trackName": "Wasted", "artistName": "Tiësto" } ] }
""".utf8)

/// Stands in for the network: answers each request from a script, and records what was asked.
private final class FakeNetwork: @unchecked Sendable {
    typealias Answer = (status: Int, body: Data)
    private let lock = NSLock()
    private var script: [Answer]
    private(set) var requests: [URL] = []

    init(_ script: [Answer]) {
        self.script = script
    }

    var fetch: ITunesClient.Fetch {
        { [self] url in
            let answer = lock.withLock { () -> Answer in
                requests.append(url)
                return script.count > 1 ? script.removeFirst() : script[0]
            }
            let response = HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: nil)!
            return (answer.body, response)
        }
    }

    var count: Int { lock.withLock { requests.count } }
}

/// A client with no waiting to speak of: a big burst and cooldowns of a few milliseconds.
private func client(_ network: FakeNetwork, burst: Int = 50) -> ITunesClient {
    ITunesClient(
        throttle: RequestThrottle(burst: burst, refillEvery: .milliseconds(5)),
        cooldownStep: .milliseconds(5), badAnswerCooldown: .milliseconds(5), fetch: network.fetch
    )
}

/// Holds answers back until it's opened, so a test can cancel a caller while its request is out.
private actor AnswerGate {
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    func open() {
        isOpen = true
        for waiter in waiting { waiter.resume() }
        waiting = []
    }
}

/// A client whose requests reach `network` at once but don't answer until `gate` opens.
private func client(_ network: FakeNetwork, heldBy gate: AnswerGate) -> ITunesClient {
    let fetch = network.fetch
    return ITunesClient(
        throttle: RequestThrottle(burst: 50, refillEvery: .milliseconds(5)),
        cooldownStep: .milliseconds(5), badAnswerCooldown: .milliseconds(5),
        fetch: { url in
            let answer = try await fetch(url)
            await gate.wait()
            return answer
        }
    )
}

/// Opens `gate` after two seconds, so a caller that should have stopped waiting but didn't fails its test
/// instead of hanging it.
private func openLater(_ gate: AnswerGate) -> Task<Void, any Error> {
    Task {
        try await Task.sleep(for: .seconds(2))
        await gate.open()
    }
}

/// Waits until `network` has been asked `count` times.
private func waitForRequests(_ network: FakeNetwork, _ count: Int) async throws {
    for _ in 0..<2000 where network.count < count { try await Task.sleep(for: .milliseconds(5)) }
    #expect(network.count >= count)
}

@Suite("iTunes client")
struct ITunesClientTests {
    @Test("A search asks once and reads the songs")
    func search() async throws {
        let network = FakeNetwork([(200, oneSong)])
        let songs = try await client(network).search("wasted tiesto", limit: 15)
        #expect(songs.map(\.title) == ["Wasted"])
        #expect(network.requests.first?.absoluteString == "https://itunes.apple.com/search?term=wasted%20tiesto&entity=song&limit=15&country=us")
    }

    @Test("A blank search asks nothing")
    func blank() async throws {
        let network = FakeNetwork([(200, oneSong)])
        #expect(try await client(network).search("   ", limit: 15).isEmpty)
        #expect(network.count == 0)
    }

    @Test("The same search twice is one request")
    func cached() async throws {
        let network = FakeNetwork([(200, oneSong)])
        let client = client(network)
        _ = try await client.search("wasted tiesto")
        _ = try await client.search("wasted tiesto")
        #expect(network.count == 1)
        _ = try await client.search("ritual tiesto")
        #expect(network.count == 2)
    }

    @Test("Searches for the same thing at once share the request")
    func sharedInFlight() async throws {
        let network = FakeNetwork([(200, oneSong)])
        let client = client(network)
        async let first = client.search("wasted tiesto")
        async let second = client.search("wasted tiesto")
        async let third = client.search("wasted tiesto")
        _ = try await [first, second, third]
        #expect(network.count == 1)
    }

    @Test("A busy service (429) is waited out and asked again")
    func retriesWhenBusy() async throws {
        let network = FakeNetwork([(429, Data()), (403, Data()), (200, oneSong)])
        let songs = try await client(network).search("wasted tiesto")
        #expect(songs.count == 1)
        #expect(network.count == 3)
    }

    @Test("Four busy answers in a row is Failure.busy, and the failure isn't kept")
    func givesUp() async throws {
        let network = FakeNetwork([(429, Data())])
        let client = client(network)
        await #expect(throws: ITunesClient.Failure.busy) { try await client.search("wasted tiesto") }
        #expect(network.count == 4)
        // Asked again later, it asks again rather than remembering the failure.
        await #expect(throws: ITunesClient.Failure.busy) { try await client.search("wasted tiesto") }
        #expect(network.count == 8)
    }

    @Test("An answer that isn't JSON is treated as busy")
    func notJSON() async throws {
        let network = FakeNetwork([(200, Data("<html>Too many requests</html>".utf8)), (200, oneSong)])
        #expect(try await client(network).search("wasted tiesto").count == 1)
        #expect(network.count == 2)
    }

    @Test("Any other failing status is an error right away")
    func otherStatus() async throws {
        let network = FakeNetwork([(500, Data())])
        await #expect(throws: ITunesClient.Failure.status(500)) { try await client(network).search("wasted tiesto") }
        #expect(network.count == 1)
    }

    @Test("An artist's songs take two requests: find the artist, then ask for the songs")
    func artistSongs() async throws {
        let artist = Data("""
        { "results": [ { "wrapperType": "artist", "artistId": 42, "artistName": "Wavedash" } ] }
        """.utf8)
        let network = FakeNetwork([(200, artist), (200, oneSong)])
        let songs = try await client(network).songs(byArtist: "wavedash")
        #expect(songs.count == 1)
        #expect(network.requests.map(\.absoluteString) == [
            "https://itunes.apple.com/search?term=wavedash&entity=musicArtist&limit=3&country=us",
            "https://itunes.apple.com/lookup?id=42&entity=song&limit=200&sort=recent&country=us",
        ])
    }

    @Test("An artist that isn't found has no songs, and no second request")
    func artistNotFound() async throws {
        let network = FakeNetwork([(200, Data(#"{ "results": [] }"#.utf8))])
        #expect(try await client(network).songs(byArtist: "nobody") .isEmpty)
        #expect(network.count == 1)
    }

    @Test("Songs by ID go 150 to a request, and the country follows the storefront")
    func lookupBatches() async throws {
        let network = FakeNetwork([(200, oneSong)])
        let client = client(network)
        await client.setCountry("DE")
        _ = try await client.songs(ids: (1...151).map(String.init))
        #expect(network.count == 2)
        #expect(network.requests[0].absoluteString.contains("country=de"))
        await client.setCountry("germany")
        #expect(await client.country == "de")
    }

    @Test("The cache is bounded")
    func cacheLimit() async throws {
        let network = FakeNetwork([(200, oneSong)])
        let client = ITunesClient(
            throttle: RequestThrottle(burst: 50, refillEvery: .milliseconds(5)), cacheLimit: 2, fetch: network.fetch
        )
        _ = try await client.search("a")
        _ = try await client.search("b")
        _ = try await client.search("c")
        #expect(network.count == 3)
        _ = try await client.search("c")
        #expect(network.count == 3)
        // "a" was the oldest and has gone.
        _ = try await client.search("a")
        #expect(network.count == 4)
    }

    @Test("A failed request isn't kept: asking again asks the service again")
    func failureForgotten() async throws {
        let network = FakeNetwork([(500, Data()), (200, oneSong)])
        let client = client(network)
        await #expect(throws: ITunesClient.Failure.status(500)) { try await client.search("wasted tiesto") }
        #expect(try await client.search("wasted tiesto").count == 1)
        #expect(network.count == 2)
    }

    @Test("A search cancelled while the throttle holds it stops waiting")
    func cancelledWhileThrottled() async throws {
        let network = FakeNetwork([(200, oneSong)])
        let client = ITunesClient(
            throttle: RequestThrottle(burst: 1, refillEvery: .seconds(3)),
            cooldownStep: .milliseconds(5), badAnswerCooldown: .milliseconds(5), fetch: network.fetch
        )
        _ = try await client.search("ritual tiesto") // spends the burst
        let waiter = Task { try await client.search("wasted tiesto") }
        try await Task.sleep(for: .milliseconds(200))
        waiter.cancel()
        // Before, it waited out the 3 seconds and answered as if nothing had happened.
        await #expect(throws: CancellationError.self) { try await waiter.value }
    }

    @Test("A cancelled caller stops waiting, and the request it shared still answers the others")
    func cancelledSharer() async throws {
        let network = FakeNetwork([(200, oneSong)])
        let gate = AnswerGate()
        let opener = openLater(gate)
        defer { opener.cancel() }
        let client = client(network, heldBy: gate)
        let leaving = Task { try await client.search("wasted tiesto") }
        let staying = Task { try await client.search("wasted tiesto") }
        try await waitForRequests(network, 1)
        leaving.cancel()
        await #expect(throws: CancellationError.self) { try await leaving.value }
        await gate.open()
        #expect(try await staying.value.count == 1)
        _ = try await client.search("wasted tiesto")
        #expect(network.count == 1)
    }

    @Test("A request whose only caller left still answers, and is kept")
    func cancelledAlone() async throws {
        let network = FakeNetwork([(200, oneSong)])
        let gate = AnswerGate()
        let opener = openLater(gate)
        defer { opener.cancel() }
        let client = client(network, heldBy: gate)
        let leaving = Task { try await client.search("wasted tiesto") }
        try await waitForRequests(network, 1)
        leaving.cancel()
        await #expect(throws: CancellationError.self) { try await leaving.value }
        await gate.open()
        #expect(try await client.search("wasted tiesto").count == 1)
        #expect(network.count == 1)
    }

    @Test("A request that fails after its only caller left isn't kept")
    func failsAfterCallerLeft() async throws {
        let network = FakeNetwork([(500, Data()), (200, oneSong)])
        let gate = AnswerGate()
        let opener = openLater(gate)
        defer { opener.cancel() }
        let client = client(network, heldBy: gate)
        let leaving = Task { try await client.search("wasted tiesto") }
        try await waitForRequests(network, 1)
        leaving.cancel()
        _ = try? await leaving.value
        await gate.open()
        // Give the failed request time to finish and be forgotten.
        try await Task.sleep(for: .milliseconds(300))
        #expect(try await client.search("wasted tiesto").count == 1)
        #expect(network.count == 2)
    }

    @Test("A cancelled caller asks nothing new of an answer already kept")
    func cancelledAtKeptAnswer() async throws {
        let network = FakeNetwork([(200, oneSong)])
        let client = client(network)
        _ = try await client.search("wasted tiesto")
        let leaving = Task { try await client.search("wasted tiesto") }
        leaving.cancel()
        _ = try? await leaving.value
        #expect(network.count == 1)
    }
}

@Suite("Request throttle")
struct RequestThrottleTests {
    @Test("A burst goes at once, then each request waits for a refill")
    func burstThenWait() async throws {
        let throttle = RequestThrottle(burst: 2, refillEvery: .milliseconds(80))
        let clock = ContinuousClock()
        let start = clock.now
        try await throttle.acquire()
        try await throttle.acquire()
        #expect(clock.now - start < .milliseconds(60))
        try await throttle.acquire()
        #expect(clock.now - start >= .milliseconds(60))
    }

    @Test("A cooldown holds every request back")
    func cooldown() async throws {
        let throttle = RequestThrottle(burst: 5, refillEvery: .milliseconds(10))
        await throttle.cooldown(.milliseconds(100))
        let clock = ContinuousClock()
        let start = clock.now
        try await throttle.acquire()
        #expect(clock.now - start >= .milliseconds(80))
    }

    @Test("A shorter cooldown never shortens a longer one")
    func cooldownKeepsLongest() async throws {
        let throttle = RequestThrottle(burst: 5, refillEvery: .milliseconds(10))
        await throttle.cooldown(.milliseconds(120))
        await throttle.cooldown(.milliseconds(1))
        let clock = ContinuousClock()
        let start = clock.now
        try await throttle.acquire()
        #expect(clock.now - start >= .milliseconds(90))
    }

    @Test("A cancelled waiter stops waiting")
    func cancellation() async throws {
        let throttle = RequestThrottle(burst: 1, refillEvery: .seconds(30))
        try await throttle.acquire()
        let waiter = Task { try await throttle.acquire() }
        try await Task.sleep(for: .milliseconds(30))
        waiter.cancel()
        await #expect(throws: CancellationError.self) { try await waiter.value }
    }
}
