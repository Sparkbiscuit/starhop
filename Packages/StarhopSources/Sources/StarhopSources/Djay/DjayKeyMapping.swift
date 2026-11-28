import StarhopCore

/// How djay's `keySignatureIndex` (0 to 23) maps to a key. **PROVISIONAL**: needs calibrating before the App
/// Store (docs/spec/sources.md, "Key index"; HANDOFF.md, open items).
///
/// The one place the mapping lives. A remotely updated config can later hand the reader another one (the
/// spec's kill switch and mapping config), and a calibrated table replaces `provisional` here.
///
/// The provisional rule (docs/research/bpm-key-program.md section 6): an even index `2n` is the major key
/// `n` semitones above C (0 = C, 2 = D flat), and each odd index is the relative minor of the major before it
/// (1 = A minor, 13 = E flat minor, 19 = F sharp minor). It matched 11 of 17 songs with known keys on Nick's
/// Mac; the misses looked like ordinary analyzer errors, which is suggestive, not proof.
///
/// Checked again 2026-11-28 (docs/research/2026-11-28-presubmission.md, `Tools/djay/key-vote.py`): of 75 songs in
/// Nick's library that Starhop has its own key estimate for, the table's key is the estimate for 47 and a relative or a
/// fifth for 17 more, and the best of 479 other tables of the same shape answers 32; 8 of 15 songs with a key two
/// sources agree on fit exactly. That rules out another order or a swapped mode flag; it can't tell a major from
/// its relative minor, which is the one pair the table makes. It stays provisional until a person has read djay's own
/// display for one song at each of the thinly covered indexes (14, 16, 22, 11, 17, 4, 10, 2, and one of 8 and 9).
///
/// To calibrate: for each index, read the key djay itself shows for one song with that index (Tools/djay/
/// key-check.py lists them from a copy of the library), or render 24 one-key loops, let djay analyze them,
/// and read the indexes back; then cross-check against rekordbox. Re-importing after a fix corrects the
/// keys, since a djay value is refreshed by a newer djay value (`SourceImporter` in StarhopStore).
public struct DjayKeyMapping: Sendable, Hashable {
    /// What a stored value calls this mapping, so a calibrated one is told apart.
    public let name: String
    /// True until the table is checked against djay's own key display.
    public let isProvisional: Bool
    /// The key for each index, 0 to 23.
    public let keys: [MusicalKey]

    /// The number of indexes: 12 majors and 12 minors.
    public static let indexCount = 24

    /// Nil unless `keys` holds each of the 24 keys exactly once.
    public init?(name: String, isProvisional: Bool, keys: [MusicalKey]) {
        guard keys.count == Self.indexCount, Set(keys).count == Self.indexCount else { return nil }
        self.name = name
        self.isProvisional = isProvisional
        self.keys = keys
    }

    /// The key for `index`, or nil outside 0...23.
    public func key(forIndex index: Int) -> MusicalKey? {
        keys.indices.contains(index) ? keys[index] : nil
    }

    /// The index for `key`, the reverse of `key(forIndex:)`.
    public func index(of key: MusicalKey) -> Int? {
        keys.firstIndex(of: key)
    }

    /// The provisional table. See the type's notes.
    public static let provisional: DjayKeyMapping = {
        let keys = (0..<indexCount).map { index in
            let major = index / 2
            return index.isMultiple(of: 2)
                ? MusicalKey(tonic: major, mode: .major)
                // The relative minor sits three semitones below its major.
                : MusicalKey(tonic: major + 9, mode: .minor)
        }
        guard let mapping = DjayKeyMapping(name: "provisional-2026-11", isProvisional: true, keys: keys) else {
            preconditionFailure("The provisional djay key table covers each of the 24 keys once.")
        }
        return mapping
    }()
}
