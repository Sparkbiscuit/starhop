import Foundation

/// Loose text keys for comparing song names, ported from the web's `normalize` (`web/src/lib/util.ts`).
///
/// The notes parser uses it to merge repeated lines; catalog matching will use it too.
public enum TextNormalizer {
    /// Lowercase, strip accents and punctuation, collapse whitespace: "Tiësto" becomes "tiesto" and
    /// "BRAND NEW CHANEL$" becomes "brand new chanel". The result is plain ASCII letters, digits and
    /// single spaces.
    ///
    /// The web does it in steps: NFKD, drop U+0300 to U+036F, ł to l, ø to o, ß to ss, lowercase, & to
    /// " and ", drop apostrophes (' ‘ ’), then every other run of characters becomes one space. This does
    /// the same in one pass over the decomposed scalars, keeping that order, so "He’s" becomes "hes" (the
    /// apostrophe goes before the punctuation turns into spaces).
    public static func normalize(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        var pendingSpace = false

        func emit(_ scalar: Unicode.Scalar) {
            if pendingSpace, !out.isEmpty {
                out.append(" ")
            }
            pendingSpace = false
            out.append(scalar)
        }

        func classify(_ scalar: Unicode.Scalar) {
            switch scalar {
            case "a"..."z", "0"..."9":
                emit(scalar)
            case "&":
                // " and ", whose spaces merge with any punctuation around it.
                pendingSpace = true
                emit("a")
                emit("n")
                emit("d")
                pendingSpace = true
            case "'", "\u{2018}", "\u{2019}":
                // Dropped outright, so the letters on either side join.
                break
            default:
                pendingSpace = true
            }
        }

        for scalar in text.decomposedStringWithCompatibilityMapping.unicodeScalars {
            switch scalar.value {
            case 0x0300...0x036F:
                continue
            case 0x0141, 0x0142:
                classify("l")
            case 0x00D8, 0x00F8:
                classify("o")
            case 0x00DF:
                classify("s")
                classify("s")
            default:
                // Full lowercase mapping, as JavaScript's toLowerCase.
                for lowered in scalar.properties.lowercaseMapping.unicodeScalars {
                    classify(lowered)
                }
            }
        }
        return String(out)
    }
}
