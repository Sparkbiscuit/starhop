import StarhopCore
import SwiftUI

extension Color {
    /// A package colour, as sRGB.
    init(_ srgb: SRGBColor) {
        self.init(.sRGB, red: srgb.red, green: srgb.green, blue: srgb.blue)
    }
}

/// The key colours as SwiftUI colours (the table lives in StarhopCore's `KeyPalette`).
extension KeyPalette {
    /// The key's colour for text and glyphs in this appearance: the web's key colour on dark, the deeper
    /// one on light.
    static func color(_ key: MusicalKey, scheme: ColorScheme) -> Color {
        Color(color(key, scheme: Scheme(scheme)))
    }

    /// The colour fills, strokes, rails, lines and placeholders are drawn from: the dark colour in both
    /// appearances, at an opacity.
    static func base(_ key: MusicalKey) -> Color {
        Color(fillBase(key))
    }

    /// The colour of the song's star on its artwork placeholder: the key's B colour (its number's outer, lighter
    /// ring on the Wheel), so the star reads bright on the field of its own colour.
    static func starColor(_ key: MusicalKey) -> Color {
        Color(color(camelotNumber: Camelot.toCamelot(key).number, b: true, scheme: .dark))
    }
}

extension KeyPalette.Scheme {
    init(_ colorScheme: ColorScheme) {
        self = colorScheme == ColorScheme.dark ? KeyPalette.Scheme.dark : KeyPalette.Scheme.light
    }
}

/// How a key reads on screen and to VoiceOver: "8A", "A minor", "A flat minor".
enum KeyName {
    /// The Camelot code, "8A". Notation, the same in every language.
    static func code(_ key: MusicalKey) -> String {
        Camelot.toCamelot(key).code
    }

    /// "B♭ minor", with the musical symbols: under the badge in the stat strip.
    static func long(_ key: MusicalKey) -> String {
        name(note: Camelot.spelling(key).noteName, mode: key.mode)
    }

    /// "B flat minor", with sharps and flats as words, for VoiceOver.
    static func spoken(_ key: MusicalKey) -> String {
        let spelling = Camelot.spelling(key)
        let letter = spelling.letter.rawValue
        let note: String = switch spelling.accidental {
        case .natural: letter
        case .flat: String(localized: .keyNoteFlat(letter))
        case .sharp: String(localized: .keyNoteSharp(letter))
        }
        return name(note: note, mode: key.mode)
    }

    /// "10B, D major": what VoiceOver says for a badge.
    static func accessibilityLabel(_ key: MusicalKey?) -> String {
        guard let key else { return String(localized: .keyUnknown) }
        return String(localized: .keySpoken(code(key), spoken(key)))
    }

    private static func name(note: String, mode: MusicalKey.Mode) -> String {
        switch mode {
        case .major: String(localized: .keyNameMajor(note))
        case .minor: String(localized: .keyNameMinor(note))
        }
    }
}
