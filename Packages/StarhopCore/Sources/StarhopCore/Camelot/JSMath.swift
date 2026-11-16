/// JavaScript's `Math` functions where Swift's standard library answers differently.
enum JSMath {
    /// `Math.round`: the nearest integer, with halves going toward positive infinity, so -1.5 rounds to -1
    /// and 2.5 to 3. Swift's `rounded()` sends halves away from zero (-1.5 to -2). Written with `floor`
    /// rather than `floor(x + 0.5)`, which gets 0.49999999999999994 wrong.
    static func round(_ x: Double) -> Double {
        guard x.isFinite else { return x }
        let floor = x.rounded(.down)
        let rounded = x - floor >= 0.5 ? floor + 1 : floor
        // Math.round(-0.5) is -0, where floor + 1 gives +0.
        return rounded == 0 && x.sign == .minus ? -0.0 : rounded
    }

    /// `Math.max` for two values: NaN if either is NaN (Swift's `max` returns the other one), and +0 over -0.
    static func max(_ a: Double, _ b: Double) -> Double {
        if a.isNaN || b.isNaN { return .nan }
        if a == 0, b == 0 { return a.sign == .plus ? a : b }
        return a > b ? a : b
    }
}
