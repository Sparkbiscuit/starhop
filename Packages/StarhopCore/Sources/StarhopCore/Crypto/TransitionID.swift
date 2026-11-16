/// Deterministic transition IDs (docs/spec/data-model.md, Transitions).
///
/// An ID is `tr:` plus the first 16 lowercase hex characters of SHA-256 over the UTF-8 text `from|to|kind`.
/// Two devices that save the same transition get the same ID, so it's also the CloudKit record name. There's
/// one transition per ordered pair and kind; a mashup has no direction, so its pair is sorted first.
public enum TransitionID {
    public static let prefix = "tr:"

    /// How many hex characters of the digest an ID keeps (64 bits).
    public static let hexLength = 16

    public static func make(from: String, to: String, kind: TransitionKind) -> String {
        var first = from
        var second = to
        // Sort by UTF-8 bytes, not by Swift's String ordering, so the rule is the same in any language.
        if kind == .mashup, second.utf8.lexicographicallyPrecedes(first.utf8) {
            swap(&first, &second)
        }
        let digest = SHA256.hexDigest("\(first)|\(second)|\(kind.rawValue)")
        return prefix + digest.prefix(hexLength)
    }
}
