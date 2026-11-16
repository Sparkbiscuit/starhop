import Foundation

/// A line from the DJ's notes that isn't a song yet (docs/spec/data-model.md, Ideas).
public struct Idea: Codable, Sendable, Hashable, Identifiable {
    public enum Kind: String, Codable, Sendable, Hashable, CaseIterable {
        /// An artist to dig into.
        case artist
        /// A free-form note.
        case note
        /// A song line that didn't match the catalog.
        case unresolved
    }

    public var id: String
    public var text: String
    public var kind: Kind
    /// The note it came from (the web's `source`), kept so imports lose nothing.
    public var source: String?
    public var createdAt: Date

    public init(id: String = UUID().uuidString, text: String, kind: Kind, source: String? = nil, createdAt: Date = Date()) {
        self.id = id
        self.text = text
        self.kind = kind
        self.source = source
        self.createdAt = createdAt
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try c.decode(String.self, forKey: .id),
            text: try c.decode(String.self, forKey: .text),
            kind: try c.decode(.kind, default: Kind.note),
            source: try c.decodeIfPresent(String.self, forKey: .source),
            createdAt: try c.decode(Date.self, forKey: .createdAt)
        )
    }
}
