import Foundation

/// Request's route (docs/design/booth.md, Request): from Now to the song asked for, through the library.
///
/// - **Straight there** when Now already has a saved transition into the request, or the two mix well on
///   their own: a route of one hop.
/// - **Otherwise RouteFinder's best route** (key, tempo, energy, and a strong pull towards saved
///   transitions; untried hops where there's no proven way), the length it finds best.
/// - **Not through songs played tonight,** while there's a route without them; the request itself may have
///   been played.
///
/// Nil when there's no route at all (the request isn't in the library, or is Now): Booth then makes the
/// request Up Next on its own, untried.
public enum BoothRoute {
    public static func route(
        from nowID: String, to requestID: String, songs: [Song], transitions: [Transition],
        played: Set<String> = [], seed: UInt64 = 1
    ) -> Route? {
        guard nowID != requestID else { return nil }
        let direct = RouteFinder.routes(
            from: nowID, to: requestID, songs: songs, transitions: transitions, hops: 1...1, seed: seed, count: 1
        ).first
        if let direct, let hop = direct.hops.first,
           hop.isSaved || RouteScoring.isGood(score: direct.score, weakest: hop.score) {
            return direct
        }
        let avoiding = songs.filter { !played.contains($0.id) || $0.id == nowID || $0.id == requestID }
        if avoiding.count < songs.count,
           let route = RouteFinder.routes(from: nowID, to: requestID, songs: avoiding, transitions: transitions, seed: seed, count: 1).first {
            return route
        }
        return RouteFinder.routes(from: nowID, to: requestID, songs: songs, transitions: transitions, seed: seed, count: 1).first
            ?? direct
    }
}

extension Route.Hop {
    /// The hop is a saved transition; otherwise it's untried, drawn dashed.
    public var isSaved: Bool {
        reasons.contains { if case .savedTransition = $0 { true } else { false } }
    }
}

extension Route {
    /// Hops that aren't saved transitions: "1 untried" on the route strip.
    public var untriedCount: Int {
        hops.filter { !$0.isSaved }.count
    }
}
