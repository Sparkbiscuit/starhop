/// A colour in OKLCH, as plain numbers: StarhopCore has no SwiftUI, so the app turns this into a `Color`.
///
/// The web writes these as CSS `oklch(74% 0.15 175 / 1)`; `lightness` is that percentage as 0 to 1.
public struct OKLCHColor: Sendable, Hashable {
    /// Perceived lightness, 0 to 1.
    public let lightness: Double
    /// Colourfulness, 0 for grey; the key colours use 0.115 and 0.15.
    public let chroma: Double
    /// Degrees around the hue wheel.
    public let hue: Double
    /// Opacity, 0 to 1.
    public let alpha: Double

    public init(lightness: Double, chroma: Double, hue: Double, alpha: Double = 1) {
        self.lightness = lightness
        self.chroma = chroma
        self.hue = hue
        self.alpha = alpha
    }
}

extension Camelot {
    /// A key's colour (the web's `keyColor`): the hue walks the wheel so harmonic neighbours look alike;
    /// minor keys (A) are deeper, 74% lightness and 0.15 chroma, and major keys (B) paler, 85% and 0.115.
    ///
    /// With no key the web uses its tertiary text colour at full opacity and a 60% grey otherwise. So this
    /// returns nil for a missing key at full opacity, meaning "use the theme's tertiary text colour", and
    /// the grey for a missing key at any other opacity.
    public static func keyColor(_ key: MusicalKey?, alpha: Double = 1) -> OKLCHColor? {
        keyColor(camelot: key.map(toCamelot), alpha: alpha)
    }

    /// The same, for a wheel position (the web's `keyColor` also takes a `Camelot`).
    public static func keyColor(camelot: CamelotKey?, alpha: Double = 1) -> OKLCHColor? {
        guard let camelot else {
            return alpha == 1 ? nil : OKLCHColor(lightness: 0.6, chroma: 0, hue: 0, alpha: alpha)
        }
        let hue = camelotHue(camelot.number)
        return camelot.letter == .a
            ? OKLCHColor(lightness: 0.74, chroma: 0.15, hue: hue, alpha: alpha)
            : OKLCHColor(lightness: 0.85, chroma: 0.115, hue: hue, alpha: alpha)
    }
}
