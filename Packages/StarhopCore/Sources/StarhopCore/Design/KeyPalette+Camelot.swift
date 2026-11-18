import Foundation

/// The key colour lookups by `MusicalKey` and `CamelotKey`. The table itself is in KeyPaletteTable.swift,
/// which the widget extension compiles too.
extension KeyPalette {
    /// The key's colour for text, glyphs, rails and map lines in `scheme`.
    public static func color(_ key: MusicalKey, scheme: Scheme) -> SRGBColor {
        color(Camelot.toCamelot(key), scheme: scheme)
    }

    public static func color(_ camelot: CamelotKey, scheme: Scheme) -> SRGBColor {
        color(camelotNumber: camelot.number, b: camelot.letter == .b, scheme: scheme)
    }

    /// The colour a badge's fill and stroke are drawn from: the dark colour in both schemes.
    public static func fillBase(_ key: MusicalKey) -> SRGBColor {
        color(Camelot.toCamelot(key), scheme: .dark)
    }

    public static func fillBase(_ camelot: CamelotKey) -> SRGBColor {
        color(camelot, scheme: .dark)
    }
}
