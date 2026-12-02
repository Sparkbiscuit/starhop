import Foundation

/// Names for a set that mustn't take one the library already has.
public enum SetNames {
    /// `name` when no set in `taken` has it (ignoring case and the spaces round it), else the first of
    /// "name 2", "name 3" and on that's free: a second shared "Friday at Kiln" becomes "Friday at Kiln 2"
    /// (docs/design/share-links.md, Adding).
    public static func unique(_ name: String, among taken: some Sequence<String>) -> String {
        func folded(_ text: String) -> String {
            text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        let used = Set(taken.map(folded))
        let base = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard used.contains(folded(base)) else { return base }
        var number = 2
        while used.contains(folded("\(base) \(number)")) { number += 1 }
        return "\(base) \(number)"
    }
}
