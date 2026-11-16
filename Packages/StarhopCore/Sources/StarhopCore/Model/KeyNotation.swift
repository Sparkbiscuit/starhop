/// How keys are written on screen. A synced setting.
///
/// Raw values match the web's `KeyNotation` (`web/src/lib/camelot.ts`): `camelot`, `open`, `musical`.
public enum KeyNotation: String, Codable, Sendable, Hashable, CaseIterable {
    /// Mixed In Key's wheel: 8A, 8B.
    case camelot
    /// Traktor's Open Key: 1m, 1d.
    case openKey = "open"
    /// Plain musical names: A minor, C major.
    case musical
}
