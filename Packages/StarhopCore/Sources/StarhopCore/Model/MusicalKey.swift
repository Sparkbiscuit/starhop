/// A musical key: a pitch class and a mode.
///
/// It matches the web's `MusicalKey` (`web/src/lib/audio/types.ts`), so a key encodes as
/// `{"mode":"minor","tonic":9}` on both sides. Camelot and Open Key are notations of this, not stored values.
public struct MusicalKey: Codable, Sendable, Hashable {
    public enum Mode: String, Codable, Sendable, Hashable, CaseIterable {
        case major
        case minor
    }

    /// Pitch class: 0 is C, 1 is C sharp or D flat, up to 11 for B.
    public let tonic: Int
    public let mode: Mode

    /// Pitch classes run 0 through 11.
    public static let tonicRange = 0...11

    /// Wraps `tonic` into 0...11, so transposing by any number of semitones lands on a real pitch class.
    public init(tonic: Int, mode: Mode) {
        self.tonic = ((tonic % 12) + 12) % 12
        self.mode = mode
    }

    /// Decoding is strict: a stored tonic outside 0...11 is corrupt data, not something to wrap.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let tonic = try container.decode(Int.self, forKey: .tonic)
        guard Self.tonicRange.contains(tonic) else {
            throw DecodingError.dataCorruptedError(
                forKey: .tonic, in: container, debugDescription: "A tonic is a pitch class from 0 to 11, not \(tonic)."
            )
        }
        self.tonic = tonic
        self.mode = try container.decode(Mode.self, forKey: .mode)
    }
}
