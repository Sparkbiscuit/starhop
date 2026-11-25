import StarhopCore
import Testing

@Suite("SongTrail")
struct SongTrailTests {
    /// "lib:a" moved to "am:1"; "lib:gone" was deleted; "am:1", "b" and "c" are in the library.
    private func live(_ id: String) -> String? {
        let aliases = SongAliasMap([SongAlias(oldID: "lib:a", newID: "am:1", createdAt: .distantPast)])
        let songs: Set<String> = ["am:1", "b", "c"]
        let now = aliases.resolve(id)
        return songs.contains(now) ? now : nil
    }

    @Test("A history follows re-keyed songs, drops gone ones and folds a song that's there twice in a row")
    func history() {
        #expect(SongTrail.following(["b", "lib:a", "c"], live: live) == ["b", "am:1", "c"])
        #expect(SongTrail.following(["b", "lib:gone", "c"], live: live) == ["b", "c"])
        // "b", then a gone song, then "b" again: Back would have gone to the same song twice.
        #expect(SongTrail.following(["b", "lib:gone", "b"], live: live) == ["b"])
        #expect(SongTrail.following(["lib:a", "am:1"], live: live) == ["am:1"])
        #expect(SongTrail.following([], live: live).isEmpty)
    }

    @Test("A path follows re-keyed stops, and goes when a stop is gone")
    func path() {
        #expect(SongTrail.followingPath(["b", "lib:a", "c"], live: live) == ["b", "am:1", "c"])
        #expect(SongTrail.followingPath(["b", "lib:gone", "c"], live: live) == nil)
        #expect(SongTrail.followingPath(["lib:a", "am:1"], live: live) == nil)
        #expect(SongTrail.followingPath(["b", "c"], live: live) == ["b", "c"])
    }
}
