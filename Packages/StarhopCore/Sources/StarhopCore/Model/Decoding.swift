extension KeyedDecodingContainer {
    /// Decodes `key` when it's present and falls back to `defaultValue` when it's missing or null.
    ///
    /// The model types decode their optional-in-spirit fields (strings, lists, flags) this way, so a record
    /// written before a field existed still reads. Fields are added, never renamed (docs/spec/data-model.md,
    /// Storage and sync), which makes "missing" the only change to expect.
    func decode<T: Decodable>(_ key: Key, default defaultValue: @autoclosure () -> T) throws -> T {
        try decodeIfPresent(T.self, forKey: key) ?? defaultValue()
    }
}
