import Foundation

/// A colour as plain sRGB components, 0 to 1. StarhopCore has no SwiftUI, so the app turns this into a
/// `Color`; the numbers live here so the contrast test can check them headless.
public struct SRGBColor: Sendable, Hashable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// `0x0BC7A6` reads as red 0x0B, green 0xC7, blue 0xA6.
    public init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// This colour at `alpha` laid over an opaque `background`, as the screen shows it.
    public func composited(alpha: Double, over background: SRGBColor) -> SRGBColor {
        SRGBColor(
            red: red * alpha + background.red * (1 - alpha),
            green: green * alpha + background.green * (1 - alpha),
            blue: blue * alpha + background.blue * (1 - alpha)
        )
    }

    /// WCAG 2 relative luminance.
    public var relativeLuminance: Double {
        func linear(_ c: Double) -> Double {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }

    /// The WCAG 2 contrast ratio between two opaque colours, 1 to 21.
    public func contrastRatio(with other: SRGBColor) -> Double {
        let a = relativeLuminance, b = other.relativeLuminance
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }
}

/// The 48 key colours (docs/design/m0-screens.md, Key colours): for each Camelot number and letter, the
/// colour on dark (the web's `keyColor`, oklch 74% .15 for A and 85% .115 for B, hue from `camelotHue`) and
/// the deeper colour light mode uses for text (oklch 46% .14 and 50% .12), converted to sRGB once and kept
/// as a literal table, so every platform draws the same hex.
///
/// A badge is the key colour as text on a fill of the dark colour at `fillOpacity`, with a stroke of the
/// dark colour at `strokeOpacity`. `KeyPaletteTests` checks every text colour is 4.5:1 or better on its fill.
public enum KeyPalette {
    public enum Scheme: Sendable, Hashable, CaseIterable {
        case dark
        case light
    }

    /// One Camelot number's four colours.
    public struct Entry: Sendable, Hashable {
        public let darkA: SRGBColor
        public let darkB: SRGBColor
        public let lightA: SRGBColor
        public let lightB: SRGBColor
    }

    /// Index 0 is Camelot 1.
    public static let entries: [Entry] = [
        entry(0x0BC7A6, 0x71E6C9, 0x026755, 0x007460),
        entry(0x68C36D, 0x9DE29F, 0x0A6B1D, 0x2F7434),
        entry(0xA8B532, 0xCBD77D, 0x575E02, 0x626A01),
        entry(0xD6A20A, 0xF0C871, 0x705302, 0x7E5E01),
        entry(0xF28E42, 0xFEBE92, 0x874300, 0x964D09),
        entry(0xFB817A, 0xFFBAB3, 0x972E2D, 0x9C433F),
        entry(0xF37FB0, 0xFFB5D1, 0x902E5C, 0x964267),
        entry(0xDA87DE, 0xF4B4F7, 0x7D3682, 0x854888),
        entry(0xB296FF, 0xD1C4FE, 0x5F439C, 0x6953A0),
        entry(0x81A8FF, 0xB6CEFF, 0x3152A5, 0x4160A7),
        entry(0x22B8FB, 0x95D7FF, 0x015F86, 0x006C97),
        entry(0x0DC1D0, 0x61E3F1, 0x02646D, 0x01717A),
    ]

    /// The badge fill is the dark key colour at 16% on dark and 14% on light.
    public static func fillOpacity(_ scheme: Scheme) -> Double {
        scheme == .dark ? 0.16 : 0.14
    }

    /// The badge stroke is the dark key colour at 35%, or 70% with Increase Contrast.
    public static func strokeOpacity(highContrast: Bool) -> Double {
        highContrast ? 0.70 : 0.35
    }

    /// The key's colour for text, glyphs, rails and map lines in `scheme`.
    public static func color(_ key: MusicalKey, scheme: Scheme) -> SRGBColor {
        color(Camelot.toCamelot(key), scheme: scheme)
    }

    public static func color(_ camelot: CamelotKey, scheme: Scheme) -> SRGBColor {
        let entry = entries[camelot.number - 1]
        switch (scheme, camelot.letter) {
        case (.dark, .a): return entry.darkA
        case (.dark, .b): return entry.darkB
        case (.light, .a): return entry.lightA
        case (.light, .b): return entry.lightB
        }
    }

    /// The colour a badge's fill and stroke are drawn from: the dark colour in both schemes.
    public static func fillBase(_ key: MusicalKey) -> SRGBColor {
        color(Camelot.toCamelot(key), scheme: .dark)
    }

    public static func fillBase(_ camelot: CamelotKey) -> SRGBColor {
        color(camelot, scheme: .dark)
    }

    private static func entry(_ darkA: UInt32, _ darkB: UInt32, _ lightA: UInt32, _ lightB: UInt32) -> Entry {
        Entry(
            darkA: SRGBColor(hex: darkA), darkB: SRGBColor(hex: darkB),
            lightA: SRGBColor(hex: lightA), lightB: SRGBColor(hex: lightB)
        )
    }
}
