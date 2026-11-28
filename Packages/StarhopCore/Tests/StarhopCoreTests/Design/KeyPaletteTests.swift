import Testing
@testable import StarhopCore

/// The key colours against docs/design/m0-screens.md and rows.md: every key's code, drawn with no fill,
/// is 4.5:1 or better on every background a code sits on.
@Suite("KeyPalette")
struct KeyPaletteTests {
    /// Where codes sit, per scheme: the window and lists (`nightNavy`), node cards (`surface1`), the focus
    /// card (`surface2`) and, on dark, a selected row (`surface3`, the iPad's tables). The map is always dark.
    static let backgrounds: [KeyPalette.Scheme: [(name: String, color: SRGBColor)]] = [
        .dark: [
            ("nightNavy", SRGBColor(hex: 0x060911)),
            ("surface1", SRGBColor(hex: 0x0E1420)),
            ("surface2", SRGBColor(hex: 0x171E2C)),
            ("surface3", SRGBColor(hex: 0x232B3C)),
        ],
        .light: [
            ("nightNavy", SRGBColor(hex: 0xF5F7FB)),
            ("surface1", SRGBColor(hex: 0xFFFFFF)),
            ("surface2", SRGBColor(hex: 0xE9EDF4)),
        ],
    ]

    @Test("The table has all 48 colours, one entry per Camelot number")
    func tableShape() {
        #expect(KeyPalette.entries.count == 12)
        let all = Set(CamelotKey.all.flatMap { key in KeyPalette.Scheme.allCases.map { KeyPalette.color(key, scheme: $0) } })
        #expect(all.count == 48, "every key and scheme has its own colour")
    }

    @Test("The spec's hexes, spot-checked", arguments: [
        (CamelotKey(number: 1, letter: .a), KeyPalette.Scheme.dark, UInt32(0x0BC7A6)),
        (CamelotKey(number: 6, letter: .b), .dark, 0xFFBAB3),
        (CamelotKey(number: 10, letter: .a), .light, 0x3152A5),
        (CamelotKey(number: 12, letter: .b), .light, 0x01717A),
    ])
    func hexes(key: CamelotKey, scheme: KeyPalette.Scheme, hex: UInt32) {
        #expect(KeyPalette.color(key, scheme: scheme) == SRGBColor(hex: hex))
    }

    @Test("Every key's code is 4.5:1 or better on every background it sits on", arguments: CamelotKey.all)
    func codeContrast(key: CamelotKey) {
        for scheme in KeyPalette.Scheme.allCases {
            let text = KeyPalette.color(key, scheme: scheme)
            for background in Self.backgrounds[scheme] ?? [] {
                let ratio = text.contrastRatio(with: background.color)
                #expect(ratio >= 4.5, "\(key.code) \(scheme) on \(background.name): \(ratio)")
            }
        }
    }

    @Test("A key's colour follows its Camelot position")
    func musicalKey() {
        let aMinor = MusicalKey(tonic: 9, mode: .minor)
        #expect(KeyPalette.color(aMinor, scheme: .dark) == KeyPalette.color(CamelotKey(number: 8, letter: .a), scheme: .dark))
        #expect(KeyPalette.fillBase(aMinor) == KeyPalette.color(aMinor, scheme: .dark))
    }

    @Test("WCAG contrast matches the known values")
    func wcag() {
        let white = SRGBColor(hex: 0xFFFFFF), black = SRGBColor(hex: 0x000000)
        #expect(abs(white.contrastRatio(with: black) - 21) < 0.0001)
        #expect(white.contrastRatio(with: white) == 1)
        // The spec's measured pairs.
        #expect(SRGBColor(hex: 0x261704).contrastRatio(with: SRGBColor(hex: 0xF7B83D)) > 9.7)
        #expect(SRGBColor(hex: 0x8D5E04).contrastRatio(with: white) > 5.5)
    }
}
