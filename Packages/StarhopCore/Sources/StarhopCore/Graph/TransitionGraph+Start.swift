extension TransitionGraph {
    /// Where the map starts when there's no last focus: the song where the longest run of saved transitions
    /// begins (the web's first-focus pick in `web/src/views/MapView.tsx`).
    ///
    /// Each song scores twice the number of songs it reaches by transitions (mashups don't lead anywhere),
    /// plus its edges out, minus half its edges in, so a song that starts a long run beats one in its
    /// middle. The first song in `songIDs` keeps a tie, as the web keeps its first. Nil when `songIDs` is
    /// empty; a library with no transitions starts on its first song.
    public func chainStart(among songIDs: some Sequence<String>) -> String? {
        var best: String?
        var bestScore = -Double.infinity
        for id in songIDs {
            var seen: Set<String> = [id]
            var queue = [id]
            var head = 0
            while head < queue.count {
                let u = queue[head]
                head += 1
                for edge in outEdges(u) where edge.transition.kind != .mashup && !seen.contains(edge.to) {
                    seen.insert(edge.to)
                    queue.append(edge.to)
                }
            }
            let d = degree(of: id)
            let score = Double(seen.count * 2) + Double(d.outgoing) - Double(d.incoming) * 0.5
            if score > bestScore {
                bestScore = score
                best = id
            }
        }
        return best
    }
}
