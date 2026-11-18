import Foundation
import Testing
@testable import StarhopCore

/// Mixed In and Back pressed on the Live Activity's expanded island, run as the app runs them: the night is
/// read back from what Booth persists (JSON, as `BoothStore` keeps it), the press is checked, Booth's own
/// change is made, and the night is persisted again.
@Suite("BoothRemote: Mixed In and Back from the Live Activity")
struct BoothRemoteTests {
    static let t0 = BoothNightTests.t0

    /// The night as a launch in the background reads it: through the store's JSON.
    static func persisted(_ night: BoothNight?) throws -> BoothNight? {
        guard let night else { return nil }
        return try JSONDecoder().decode(BoothNight.self, from: JSONEncoder().encode(night))
    }

    /// What the app does with a press: check it, then make Booth's change (`BoothModel.perform`).
    static func press(_ action: BoothRemote.Action, nightID: String, on night: inout BoothNight?, at date: Date) -> BoothRemote.Outcome {
        let outcome = BoothRemote.check(action, nightID: nightID, night: night)
        guard outcome == .applies else { return outcome }
        switch action {
        case .mixIn: night?.mixIn(at: date, in: nil)
        case .back: night?.back()
        }
        return outcome
    }

    static func nightWithUpNext() -> BoothNight {
        var night = BoothNight.song("a", at: t0)
        night.choose("b", source: .proven)
        return night
    }

    @Test("Mixed In: Up Next becomes Now, there's no Up Next, and Back returns to the song before")
    func mixIn() throws {
        var night = try Self.persisted(Self.nightWithUpNext())
        let id = try #require(night?.id)
        #expect(Self.press(.mixIn, nightID: id, on: &night, at: Self.t0.addingTimeInterval(200)) == .applies)
        let after = try #require(try Self.persisted(night))
        #expect(after.nowID == "b")
        #expect(after.upNext == nil)
        #expect(after.previousID == "a")
        #expect(after.now?.mixedInAt == Self.t0.addingTimeInterval(200))
        // The glance the activity is updated with: Mixed In is gone, Back goes to "a".
        let songs = BoothGlanceTests.songs(["a", "b"])
        let glance = try #require(BoothGlanceTests.glance(after, songs: songs, links: []))
        #expect(glance.next == nil)
        #expect(glance.backTo == "a")
    }

    @Test("Back: the last Mixed In is taken back, and it's Up Next again")
    func back() throws {
        var night: BoothNight? = Self.nightWithUpNext()
        night?.mixIn(at: Self.t0.addingTimeInterval(200), in: nil)
        night = try Self.persisted(night)
        let id = try #require(night?.id)
        #expect(Self.press(.back, nightID: id, on: &night, at: Self.t0.addingTimeInterval(210)) == .applies)
        let after = try #require(try Self.persisted(night))
        #expect(after.nowID == "a")
        #expect(after.upNext?.songID == "b")
        #expect(!after.canGoBack)
        // On the first song again, the activity has no Back.
        let glance = try #require(BoothGlanceTests.glance(after, songs: BoothGlanceTests.songs(["a", "b"]), links: []))
        #expect(glance.backTo == nil)
        #expect(glance.next?.songID == "b")
    }

    @Test("Mixed In with no Up Next does nothing")
    func mixInWithoutUpNext() throws {
        var night = try Self.persisted(BoothNight.song("a", at: Self.t0))
        let before = night
        let id = try #require(night?.id)
        #expect(Self.press(.mixIn, nightID: id, on: &night, at: Self.t0.addingTimeInterval(60)) == .nothingToDo)
        #expect(night == before)
    }

    @Test("Back on the night's first song does nothing")
    func backOnFirstSong() throws {
        var night = try Self.persisted(Self.nightWithUpNext())
        let before = night
        let id = try #require(night?.id)
        #expect(Self.press(.back, nightID: id, on: &night, at: Self.t0.addingTimeInterval(60)) == .nothingToDo)
        #expect(night == before)
    }

    @Test("A press from another night's activity, or after End, does nothing")
    func otherNightOrEnded() throws {
        var night = try Self.persisted(Self.nightWithUpNext())
        let before = night
        #expect(Self.press(.mixIn, nightID: "an older night", on: &night, at: Self.t0) == .otherNight)
        #expect(night == before)
        var ended: BoothNight?
        #expect(Self.press(.mixIn, nightID: before?.id ?? "", on: &ended, at: Self.t0) == .noNight)
        #expect(ended == nil)
    }

    @Test("Booth opened empty has nothing to mix in or take back")
    func emptyNight() {
        let night = BoothNight()
        #expect(BoothRemote.check(.mixIn, nightID: night.id, night: night) == .nothingToDo)
        #expect(BoothRemote.check(.back, nightID: night.id, night: night) == .nothingToDo)
    }

    @Test("Mixed In along a request's route moves the route on, as Booth's button does")
    func mixInAlongRoute() throws {
        var night: BoothNight? = BoothNight.song("a", at: Self.t0)
        night?.requestSong("c")
        night?.setRoute(["a", "b", "c"], to: "c")
        night = try Self.persisted(night)
        let id = try #require(night?.id)
        #expect(Self.press(.mixIn, nightID: id, on: &night, at: Self.t0.addingTimeInterval(120)) == .applies)
        #expect(night?.nowID == "b")
        #expect(night?.upNext?.songID == "c")
        #expect(night?.upNext?.source == .route)
    }
}
