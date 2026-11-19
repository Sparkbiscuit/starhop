import Foundation
import StarhopCore

/// The splits. Which songs are held out is fixed in a set's labels before the first run and never moved.
/// `train` is only for a set that trains a model (fma-keys): those songs are the model's, so no report or
/// record counts them in its pooled numbers (they get a column of their own).
public enum Split {
    public static let train = "train"
    public static let tuning = "tuning"
    public static let heldout = "heldout"
    public static let all = [train, tuning, heldout]
}

/// The genres the plan reports by, in its order. A set may add others (previews-71 has rock); they follow.
public enum Genre {
    public static let planned = ["dance", "pop", "hip-hop", "german-rap"]

    /// The planned four first, always, then any others in the labels, alphabetically.
    public static func ordered(_ present: some Sequence<String>) -> [String] {
        planned + Set(present).subtracting(planned).sorted()
    }
}

/// One labelled track. `id` is the track's name in every file that mentions it: the audio file's stem, the
/// feature line's `id`.
public struct Label: Codable, Sendable, Hashable {
    public var id: String
    public var artist: String
    public var title: String
    public var genre: String
    /// "tuning" or "heldout", or "train" in a set that trains a model.
    public var split: String
    /// The published tempo, as published (171 for Blinding Lights, not folded). Nil when the set has none.
    public var bpm: Double?
    /// True when sources disagree about the tempo: the song is left out of the BPM metrics.
    public var bpmDisputed: Bool?
    /// The published key in words ("Eb minor", "C# major"), whatever its confidence. Nil when the set has none.
    public var key: String?
    /// True when the key has at least two votes and twice the runner-up's (docs/spec/bpm-key.md, Ground truth);
    /// the headline key metrics count these songs only. Absent means confirmed.
    public var keyConfirmed: Bool?

    public init(
        id: String, artist: String, title: String, genre: String, split: String, bpm: Double? = nil,
        bpmDisputed: Bool? = nil, key: String? = nil, keyConfirmed: Bool? = nil
    ) {
        self.id = id
        self.artist = artist
        self.title = title
        self.genre = genre
        self.split = split
        self.bpm = bpm
        self.bpmDisputed = bpmDisputed
        self.key = key
        self.keyConfirmed = keyConfirmed
    }

    /// The key whatever its confidence, nil when there's no label.
    public var labelledKey: MusicalKey? {
        key.flatMap { Camelot.parseKey($0) }
    }

    public var hasConfirmedKey: Bool {
        labelledKey != nil && (keyConfirmed ?? true)
    }

    /// The tempo the BPM metrics count: nil when there's none or the sources disagree.
    public var countedBPM: Double? {
        guard let bpm, bpm > 0, !(bpmDisputed ?? false) else { return nil }
        return bpm
    }

    public var display: String {
        "\(artist) - \(title)"
    }
}

public enum LabelError: Error, CustomStringConvertible {
    case missing(URL)
    case invalid(String)

    public var description: String {
        switch self {
        case .missing(let url): "no labels at \(url.path)"
        case .invalid(let message): message
        }
    }
}

/// A set's labels: `data/<set>/labels.json`.
public struct LabelSet: Codable, Sendable {
    /// What the audio is. It picks the targets a report prints.
    public enum Kind: String, Codable, Sendable {
        /// 30 second clips (Apple previews): the preview targets.
        case preview
        /// Whole tracks: the full-track targets.
        case file
    }

    public var set: String
    public var kind: Kind
    /// Where the labels came from and what to know before trusting them.
    public var about: String
    public var tracks: [Label]

    public init(set: String, kind: Kind, about: String, tracks: [Label]) {
        self.set = set
        self.kind = kind
        self.about = about
        self.tracks = tracks
    }

    public static func directory(_ set: String, data: URL = EvalPaths.data) -> URL {
        data.appending(path: set, directoryHint: .isDirectory)
    }

    public static func load(_ set: String, data: URL = EvalPaths.data) throws -> LabelSet {
        try load(file: directory(set, data: data).appending(path: "labels.json"), expecting: set)
    }

    /// Labels from any file, for a set whose truth lives outside the repo (the owner's own files, under
    /// build/datasets/). `name`, when given, must be the set the file says it is.
    public static func load(file url: URL, expecting name: String? = nil) throws -> LabelSet {
        guard let bytes = try? Data(contentsOf: url) else { throw LabelError.missing(url) }
        let labels: LabelSet
        do {
            labels = try JSONDecoder().decode(LabelSet.self, from: bytes)
        } catch {
            throw LabelError.invalid("\(url.path) won't decode: \(error)")
        }
        try labels.validate(expecting: name)
        return labels
    }

    /// Every id once, every split known, every key readable: a typo in a label would otherwise score as a
    /// quiet miss.
    public func validate(expecting name: String? = nil) throws {
        if let name, name != set { throw LabelError.invalid("labels.json says set \"\(set)\" but sits in \(name)") }
        var seen = Set<String>()
        for track in tracks {
            guard seen.insert(track.id).inserted else { throw LabelError.invalid("id \(track.id) appears twice") }
            guard Split.all.contains(track.split) else {
                throw LabelError.invalid("\(track.display): split \"\(track.split)\" is not train, tuning or heldout")
            }
            if let key = track.key, track.labelledKey == nil {
                throw LabelError.invalid("\(track.display): can't read the key \"\(key)\"")
            }
            if track.bpm == nil && track.key == nil {
                throw LabelError.invalid("\(track.display): no tempo and no key")
            }
        }
    }

    public var genres: [String] {
        Genre.ordered(tracks.map(\.genre))
    }

    /// The names of the sets that have labels under `data`.
    public static func available(data: URL = EvalPaths.data) -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: data.path)) ?? []
        return names.filter {
            FileManager.default.fileExists(atPath: directory($0, data: data).appending(path: "labels.json").path)
        }.sorted()
    }
}

/// Where things live: the package's own folder, found from this file, as mixcheck-eval finds recorded.json.
public enum EvalPaths {
    /// Tools/analysis-eval.
    public static var package: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    /// The repository: two folders above the package.
    public static var repo: URL {
        package.deletingLastPathComponent().deletingLastPathComponent()
    }

    /// Labels and cached features, per set. No audio, ever.
    public static var data: URL {
        package.appending(path: "data", directoryHint: .isDirectory)
    }

    public static var recorded: URL {
        package.appending(path: "recorded.json")
    }
}
