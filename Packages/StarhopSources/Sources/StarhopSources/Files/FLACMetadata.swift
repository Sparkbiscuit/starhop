import Foundation

/// What a FLAC file says in its own metadata blocks, read without AVFoundation: its Vorbis comments (TITLE,
/// ARTIST, BPM, INITIALKEY, KEY, ISRC, COMMENT and the rest) and its length from the STREAMINFO block.
///
/// AVFoundation opens FLAC and, on current systems, shows the Vorbis comments, but not always: a FLAC with an
/// ID3v2 tag stuck in front of it (some taggers write one) opens with only that tag's few frames, and the
/// comments, where the BPM and key usually are, never show. The format is plain enough to read directly
/// (xiph.org/flac/format.html): the marker "fLaC", then metadata blocks, each a one byte header (the last
/// block's top bit, then the type), a 24-bit big-endian length and the body. `AudioFileReader` fills what
/// AVFoundation left empty from this, so the two never disagree about a field they both have.
struct FLACMetadata: Sendable, Hashable {
    struct Comment: Sendable, Hashable {
        /// As written ("BPM", "initialkey"): Vorbis names are case-insensitive, so compare folded.
        var name: String
        var value: String
    }

    var comments: [Comment] = []
    /// From STREAMINFO: total samples over the sample rate.
    var duration: TimeInterval?

    /// The block types this reads.
    private static let streamInfo: UInt8 = 0
    private static let vorbisComment: UInt8 = 4
    /// A comment block larger than this is left alone (the format allows 16 MB; real ones are a few KB, and
    /// a picture has a block of its own).
    private static let largestCommentBlock = 1 << 20
    /// Blocks looked through before giving up on a file that never says which is last.
    private static let mostBlocks = 128
    /// Stacked ID3v2 tags skipped ahead of the marker.
    private static let mostID3Tags = 4

    /// The metadata of the FLAC at `url`; nil when it isn't one (no "fLaC" marker, or nothing after it that
    /// reads), or can't be opened.
    static func read(from url: URL) -> FLACMetadata? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd() else { return nil }
        return parse(size: size) { offset, count in
            guard (try? handle.seek(toOffset: offset)) != nil, let data = try? handle.read(upToCount: count),
                  data.count == count else { return nil }
            return data
        }
    }

    /// The metadata of FLAC bytes in memory.
    init?(data: Data) {
        guard let metadata = Self.parse(size: UInt64(data.count), bytes: { offset, count in
            let start = Int(offset)
            guard start + count <= data.count else { return nil }
            return data.subdata(in: (data.startIndex + start)..<(data.startIndex + start + count))
        }) else { return nil }
        self = metadata
    }

    private init(comments: [Comment], duration: TimeInterval?) {
        self.comments = comments
        self.duration = duration
    }

    /// Walks the blocks. `bytes(offset, count)` answers exactly `count` bytes at `offset`, or nil past the end.
    private static func parse(size: UInt64, bytes: (UInt64, Int) -> Data?) -> FLACMetadata? {
        var offset: UInt64 = 0
        // ID3v2 tags in front: "ID3", two version bytes, a flags byte, a 28-bit syncsafe size, then a
        // footer's ten bytes more when the footer flag is set.
        for _ in 0..<mostID3Tags {
            guard let header = bytes(offset, 10), header.starts(with: Array("ID3".utf8)) else { break }
            let sizeBytes = [UInt8](header)[6...9]
            guard sizeBytes.allSatisfy({ $0 < 0x80 }) else { return nil }
            let tag = sizeBytes.reduce(0) { $0 << 7 | UInt64($1) }
            offset += 10 + tag + ([UInt8](header)[5] & 0x10 != 0 ? 10 : 0)
        }
        guard let marker = bytes(offset, 4), marker.elementsEqual(Array("fLaC".utf8)) else { return nil }
        offset += 4

        var comments: [Comment] = []
        var duration: TimeInterval?
        var sawStreamInfo = false
        for _ in 0..<mostBlocks {
            guard let header = bytes(offset, 4) else { break }
            let head = [UInt8](header)
            let isLast = head[0] & 0x80 != 0
            let type = head[0] & 0x7F
            let length = Int(head[1]) << 16 | Int(head[2]) << 8 | Int(head[3])
            offset += 4
            guard offset + UInt64(length) <= size else { break }
            if type == streamInfo, length >= 18, let body = bytes(offset, 18) {
                sawStreamInfo = true
                duration = streamInfoDuration([UInt8](body))
            } else if type == vorbisComment, length <= largestCommentBlock, let body = bytes(offset, length) {
                comments += vorbisComments([UInt8](body))
            }
            offset += UInt64(length)
            if isLast { break }
        }
        guard sawStreamInfo || !comments.isEmpty else { return nil }
        return FLACMetadata(comments: comments, duration: duration)
    }

    /// STREAMINFO: 16 bits each of smallest and largest block size, 24 each of smallest and largest frame
    /// size, then 20 bits of sample rate, 3 of channels less one, 5 of bits per sample less one, and 36 bits of
    /// total samples. Nil unless both rate and total are there (a total of 0 means it isn't known).
    private static func streamInfoDuration(_ body: [UInt8]) -> TimeInterval? {
        let rate = UInt64(body[10]) << 12 | UInt64(body[11]) << 4 | UInt64(body[12]) >> 4
        let total = UInt64(body[13] & 0x0F) << 32 | UInt64(body[14]) << 24 | UInt64(body[15]) << 16
            | UInt64(body[16]) << 8 | UInt64(body[17])
        guard rate > 0, total > 0 else { return nil }
        return Double(total) / Double(rate)
    }

    /// A VORBIS_COMMENT body, all lengths little endian: the vendor string (skipped), a count, then that many
    /// "NAME=value" UTF-8 strings. A length that runs past the block ends the list; nothing here traps on one.
    private static func vorbisComments(_ body: [UInt8]) -> [Comment] {
        var index = 0
        func word() -> Int? {
            guard index + 4 <= body.count else { return nil }
            let value = Int(body[index]) | Int(body[index + 1]) << 8 | Int(body[index + 2]) << 16 | Int(body[index + 3]) << 24
            index += 4
            return value
        }
        guard let vendor = word(), vendor <= body.count - index else { return [] }
        index += vendor
        guard let count = word() else { return [] }
        var comments: [Comment] = []
        for _ in 0..<min(count, body.count / 4) {
            guard let length = word(), length <= body.count - index else { break }
            let entry = String(decoding: body[index..<(index + length)], as: UTF8.self)
            index += length
            guard let equals = entry.firstIndex(of: "=") else { continue }
            let name = entry[..<equals].trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            comments.append(Comment(name: name, value: String(entry[entry.index(after: equals)...])))
        }
        return comments
    }
}
