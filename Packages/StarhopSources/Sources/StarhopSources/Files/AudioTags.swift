import Foundation
import StarhopCore

/// What a music file's tags say, as text, before anything is made of it (docs/spec/sources.md, "Files and
/// tags"). `AudioFileReader` fills one from AVFoundation's metadata; `track(id:fingerprint:at:)` reads it.
public struct AudioTags: Sendable, Hashable {
    public var title: String?
    public var artist: String?
    public var album: String?
    public var genre: String?
    /// ID3 TSRC, or an ISRC atom.
    public var isrc: String?
    /// ID3 TBPM, MP4 `tmpo`, Vorbis BPM.
    public var bpm: String?
    /// ID3 TKEY, MP4 `----:com.apple.iTunes:initialkey`, Vorbis INITIALKEY.
    public var key: String?
    /// Every comment: Mixed In Key writes "8A - 126" in one.
    public var comments: [String]
    /// The "Serato Autotags" GEOB frame's bytes, when the file has one.
    public var seratoAutotags: Data?
    /// The audio's length, in seconds.
    public var duration: TimeInterval?

    public init(
        title: String? = nil, artist: String? = nil, album: String? = nil, genre: String? = nil, isrc: String? = nil,
        bpm: String? = nil, key: String? = nil, comments: [String] = [], seratoAutotags: Data? = nil,
        duration: TimeInterval? = nil
    ) {
        self.title = title
        self.artist = artist
        self.album = album
        self.genre = genre
        self.isrc = isrc
        self.bpm = bpm
        self.key = key
        self.comments = comments
        self.seratoAutotags = seratoAutotags
        self.duration = duration
    }

    /// What a tag's identifier names, for the fields above.
    public enum Field: Sendable, Hashable {
        case title, artist, album, genre, isrc, bpm, key, comment, serato
    }

    /// The field an AVFoundation metadata identifier ("id3/TBPM", "itsk/tmpo", "itlk/com.apple.iTunes:initialkey",
    /// "common/title") or a Vorbis comment's name holds, or nil for one this doesn't read.
    public static func field(forIdentifier identifier: String) -> Field? {
        // iTunes atoms spell their © as "%A9" (a Mac Roman byte), which isn't UTF-8 percent-encoding.
        let mapped = identifier.replacingOccurrences(of: "%A9", with: "©", options: .caseInsensitive)
        let decoded = mapped.removingPercentEncoding ?? mapped
        let name = (decoded.split(separator: "/", maxSplits: 1).last.map(String.init) ?? decoded).lowercased()
        let leaf = name.split(whereSeparator: { $0 == ":" || $0 == "." }).last.map(String.init) ?? name
        switch name {
        case "tit2", "tt2", "©nam", "title", "common/title": return .title
        case "tpe1", "tp1", "©art", "artist", "common/artist": return .artist
        case "talb", "tal", "©alb", "album", "common/albumname", "albumname": return .album
        case "tcon", "tco", "©gen", "gnre", "genre", "common/type": return .genre
        case "tsrc", "isrc": return .isrc
        case "tbpm", "tbp", "tmpo", "bpm": return .bpm
        case "tkey", "tke", "initialkey", "initial key", "key": return .key
        case "comm", "com", "©cmt", "comment", "description": return .comment
        default: break
        }
        switch leaf {
        case "initialkey": return .key
        case "isrc": return .isrc
        case "bpm", "tempo": return .bpm
        default: return nil
        }
    }

    // MARK: - Filling the fields

    /// Takes `value` for `field`: the first value a field gets is kept, and every distinct comment is.
    mutating func fill(_ field: Field, with value: String) {
        switch field {
        case .title: title = title ?? value
        case .artist: artist = artist ?? value
        case .album: album = album ?? value
        case .genre: genre = genre ?? value
        case .isrc: isrc = isrc ?? value
        case .bpm: bpm = bpm ?? value
        case .key: key = key ?? value
        case .comment: if !comments.contains(value) { comments.append(value) }
        case .serato: break
        }
    }

    /// A FLAC's Vorbis comments, for the fields nothing has filled yet, and its length when the file's own
    /// reading gave none. A name is read as AVFoundation's identifier for it would be ("vorb/BPM").
    mutating func fill(from flac: FLACMetadata) {
        for comment in flac.comments {
            guard let field = Self.field(forIdentifier: "vorb/" + comment.name),
                  let value = comment.value.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty else { continue }
            fill(field, with: value)
        }
        if duration == nil { duration = flac.duration }
    }

    // MARK: - Reading the tags

    /// The file as a track: its title (the file's own name when it has none), artist, album and ISRC, its
    /// length, and its BPM and key with their source:
    /// - Mixed In Key (tier 1) when a comment holds its "8A - 126" (or "8A - Energy 6") and agrees with the
    ///   key tag, or stands alone;
    /// - Serato (tier 1) for the BPM in its "Serato Autotags" frame, and the key tag beside it;
    /// - bare tags (tier 3) otherwise: anyone could have written them.
    public func track(id: String, fileName: String, fingerprint: String?, at date: Date) -> ImportedTrack {
        let mixedInKey = comments.lazy.compactMap(Self.mixedInKeyComment).first
        let tagKey = key.flatMap { Camelot.parseKey($0.trimmingCharacters(in: .whitespaces)) }
        let tagBPM = bpm.flatMap(Self.bpmValue)
        let seratoBPM = seratoAutotags.flatMap(Self.seratoBPM)

        var bpmValue: ResolvedValue<Double>?
        var keyValue: ResolvedValue<MusicalKey>?
        if let mixedInKey, tagKey == nil || tagKey == mixedInKey.key {
            keyValue = ResolvedValue(value: mixedInKey.key, source: .mixedInKey, confidence: 1, date: date)
            if let mikBPM = mixedInKey.bpm, tagBPM == nil || abs((tagBPM ?? mikBPM) - mikBPM) <= 1 {
                bpmValue = ResolvedValue(value: tagBPM ?? mikBPM, source: .mixedInKey, confidence: 1, date: date)
            }
        }
        if bpmValue == nil, let seratoBPM {
            bpmValue = ResolvedValue(value: seratoBPM, source: .serato, confidence: 1, date: date)
        }
        if keyValue == nil, let tagKey {
            let source: ValueSource = seratoBPM != nil ? .serato : .fileTags
            keyValue = ResolvedValue(value: tagKey, source: source, confidence: source == .serato ? 1 : 0.5, date: date)
        }
        if bpmValue == nil, let tagBPM {
            bpmValue = ResolvedValue(value: tagBPM, source: .fileTags, confidence: 0.5, date: date)
        }

        let stem = (fileName as NSString).deletingPathExtension
        let title = title?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? stem
        let isrc = isrc.flatMap(ImportedTrack.wellFormedISRC)
        return ImportedTrack(
            id: id,
            title: title,
            artist: artist?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            album: album?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            genre: genre?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
            isrc: isrc,
            durationMs: duration.flatMap { ImportedDuration.fromSeconds($0) },
            durationSource: .file,
            bpm: bpmValue,
            key: keyValue,
            refs: SongRefs(fileFingerprint: fingerprint),
            fallbackSongID: isrc.map(SongID.isrc) ?? fingerprint.map { SongID.file(fingerprint: $0) }
        )
    }

    /// A BPM tag: "128", "127.98", "128,00"; nil outside 40 to 400.
    static func bpmValue(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value >= 40, value < 400 else { return nil }
        return (value * 100).rounded() / 100
    }

    /// Mixed In Key's comment: a Camelot key, a dash, then the BPM or "Energy n" ("8A - 126", "08A - 125.5",
    /// "8A - Energy 6"). Nil for any other comment.
    static func mixedInKeyComment(_ text: String) -> (key: MusicalKey, bpm: Double?)? {
        let parts = text.split(separator: "-", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2 else { return nil }
        let camelot = parts[0]
        guard camelot.count <= 3, let last = camelot.last, "AaBb".contains(last), camelot.dropLast().allSatisfy(\.isNumber),
              let key = Camelot.parseKey(camelot)
        else { return nil }
        let rest = parts[1]
        if rest.lowercased().hasPrefix("energy") { return (key, nil) }
        let number = rest.prefix { $0.isNumber || $0 == "." }
        guard !number.isEmpty, let bpm = bpmValue(String(number)) else { return nil }
        return (key, bpm)
    }

    /// The BPM in a "Serato Autotags" GEOB frame: two version bytes, then ASCII strings each ending in a
    /// zero byte, the BPM first ("128.00"). The bytes may come with the frame's own header (its encoding,
    /// MIME type, file name and description) in front, so the frame's description is looked for first.
    static func seratoBPM(_ data: Data) -> Double? {
        var bytes = [UInt8](data)
        let marker = Array("Serato Autotags".utf8) + [0]
        if let range = bytes.firstRange(of: marker) {
            bytes = Array(bytes[range.upperBound...])
        }
        guard bytes.count > 3, bytes[0] == 1, bytes[1] == 1 else { return nil }
        let text = bytes.dropFirst(2).prefix { $0 != 0 }
        return String(bytes: text, encoding: .ascii).flatMap(bpmValue)
    }
}
