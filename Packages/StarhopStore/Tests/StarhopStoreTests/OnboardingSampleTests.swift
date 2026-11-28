import Foundation
import StarhopCore
import Testing
@testable import StarhopStore

/// Onboarding's sample sky (docs/design/onboarding.md, The sample): the app bundles
/// App/Resources/Onboarding/sample.segue.json and restores it into an in-memory library of its own
/// (App/Onboarding/OnboardingSky.swift). Page 2 draws the gold route through five of its songs.
@Suite("Onboarding's sample")
struct OnboardingSampleTests {
    static let sample = StoreFixture.repoRoot.appending(path: "App/Resources/Onboarding/sample.segue.json")

    /// `OnboardingSample.route`, from what's playing to the request.
    static let route = ["demo:tidewater", "demo:glasshouse", "demo:low-orbit", "demo:last-tram-home", "demo:velvet-static"]

    @Test("It restores 18 songs into an in-memory library, with the route's five songs linked in order")
    func restores() throws {
        let database = try StarhopDatabase.inMemory()
        let summary = try database.importer.importFile(at: Self.sample)
        #expect(summary.songs.added == 18)
        #expect(try database.songs.count() == 18)
        #expect(summary.skippedTransitions == 0)

        let transitions = try database.transitions.all()
        for (from, to) in zip(Self.route, Self.route.dropFirst()) {
            #expect(transitions.contains { $0.from == from && $0.to == to && $0.deletedAt == nil }, "\(from) mixes into \(to)")
        }
        // Every song is on the map: none is left without a line.
        let linked = Set(transitions.flatMap { [$0.from, $0.to] })
        #expect(linked.count == 18)
    }
}
