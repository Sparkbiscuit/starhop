/// Orders complete reason clauses by what to keep when there is limited space.
public enum ReasonClauseSelection {
    public static func candidates(reasons: [String], basis: [String]) -> [[String]] {
        let endings = selections(basis[...])
        guard let opening = reasons.first else { return endings }

        let middles = selections(reasons.dropFirst())
        return endings.flatMap { ending in
            middles.map { [opening] + $0 + ending }
        } + [[]]
    }

    /// Keeping an earlier clause takes priority over any combination of later ones.
    private static func selections(_ clauses: ArraySlice<String>) -> [[String]] {
        clauses.reversed().reduce([[]]) { partial, clause in
            partial.map { [clause] + $0 } + partial
        }
    }
}
