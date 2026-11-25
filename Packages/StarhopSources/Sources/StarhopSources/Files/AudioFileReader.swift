import AVFoundation
import Foundation
import StarhopCore
import UniformTypeIdentifiers

/// Why music files didn't read.
public enum AudioFileError: Error, Sendable, Hashable {
    /// None of the files was one AVFoundation could open.
    case noAudio
}

/// Reads music files' tags with AVFoundation (docs/spec/sources.md, "Files and tags"): whatever it opens
/// (MP3, AAC, ALAC, WAV, AIFF, FLAC). Only the tags and the length are read, plus the first and last 256 KB
/// for the file's fingerprint (`SongID.fileFingerprint`); the audio is never copied or kept
/// (docs/spec/legal.md). The caller holds the files' security scope.
public struct AudioFileReader: Sendable {
    /// How one file is read: `read(_:id:at:)`, unless a test stands in.
    typealias FileRead = @Sendable (URL, String, Date) async -> ImportedTrack?

    private let readFile: FileRead?

    public init() {
        readFile = nil
    }

    init(readFile: @escaping FileRead) {
        self.readFile = readFile
    }

    /// The longest one file may take to read. A file on a drive that stopped answering, or one iCloud won't
    /// download, never came back, and the import sat reading it with nothing to press; it's skipped now, as
    /// a file that won't open is.
    public static let fileTimeLimit: Duration = .seconds(30)

    /// The file name extensions the app offers to import as music.
    public static let extensions: Set<String> = ["mp3", "m4a", "aac", "alac", "wav", "wave", "aif", "aiff", "aifc", "flac", "caf", "mp4"]

    /// True when `url` looks like a music file, by its type or its extension.
    public static func isAudio(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if extensions.contains(ext) { return true }
        guard let type = UTType(filenameExtension: ext) else { return false }
        return type.conforms(to: .audio)
    }

    /// Every file that reads, as a batch, in the order given; the ones that don't read, or take longer than
    /// `fileTimeLimit`, are counted as skipped. A file listed twice, or two copies of one file, come in once.
    /// Cancelling the task stops it at the next file: what has read so far is the batch (or `noAudio` when
    /// that's nothing), for a caller that has stopped listening. `progress` hears how many files are done,
    /// of how many, after each (read or skipped), for the import's "Reading 37 of 150".
    public func read(
        _ urls: [URL], at date: Date = Date(), fileTimeLimit: Duration = AudioFileReader.fileTimeLimit,
        progress: (@Sendable (_ done: Int, _ total: Int) -> Void)? = nil
    ) async throws(AudioFileError) -> ImportBatch {
        var tracks: [ImportedTrack] = []
        var seen: Set<String> = []
        var skipped = 0
        for (index, url) in urls.enumerated() {
            guard !Task.isCancelled else { break }
            let id = "f\(index)"
            let reader = self
            let read = await TimeLimit.run(fileTimeLimit) {
                if let readFile = reader.readFile { return await readFile(url, id, date) }
                return await reader.read(url, id: id, at: date)
            }
            defer { progress?(index + 1, urls.count) }
            guard let track = read ?? nil else {
                skipped += 1
                continue
            }
            guard seen.insert(track.fallbackSongID).inserted else { continue }
            tracks.append(track)
        }
        guard !tracks.isEmpty else { throw .noAudio }
        return ImportBatch(source: .audioFiles, tracks: tracks, skipped: skipped)
    }

    /// One file as a track, or nil when AVFoundation can't open it as audio.
    public func read(_ url: URL, id: String, at date: Date = Date()) async -> ImportedTrack? {
        guard let tags = await tags(of: url) else { return nil }
        return tags.track(id: id, fileName: url.lastPathComponent, fingerprint: Self.fingerprint(of: url), at: date)
    }

    /// The file's tags and length; nil when it has no audio.
    public func tags(of url: URL) async -> AudioTags? {
        let asset = AVURLAsset(url: url)
        guard let tracks = try? await asset.loadTracks(withMediaType: .audio), !tracks.isEmpty else { return nil }
        var tags = AudioTags()
        if let duration = try? await asset.load(.duration), duration.isNumeric {
            tags.duration = duration.seconds
        }
        var items: [AVMetadataItem] = []
        if let formats = try? await asset.load(.availableMetadataFormats) {
            for format in formats {
                items += (try? await asset.loadMetadata(for: format)) ?? []
            }
        }
        // The common keys last: a format's own tag says more (an ID3 TIT2 over the common title).
        items += (try? await asset.load(.commonMetadata)) ?? []
        for item in items {
            await read(item, into: &tags)
        }
        // A FLAC's own Vorbis comments fill what AVFoundation left empty: with an ID3v2 tag in front of the
        // file it shows that tag's frames and none of the comments, which is where a FLAC's BPM and key are.
        if let flac = FLACMetadata.read(from: url) {
            tags.fill(from: flac)
        }
        return tags
    }

    private func read(_ item: AVMetadataItem, into tags: inout AudioTags) async {
        let identifier = item.identifier?.rawValue
            ?? item.commonKey.map { "common/" + $0.rawValue }
            ?? (item.key as? String).map { "key/" + $0 }
        guard let identifier, let field = AudioTags.field(forIdentifier: identifier) else {
            if item.identifier?.rawValue == "id3/GEOB", tags.seratoAutotags == nil,
               let data = try? await item.load(.dataValue), AudioTags.seratoBPM(data) != nil {
                tags.seratoAutotags = data
            }
            return
        }
        let text: String?
        if let string = try? await item.load(.stringValue) {
            text = string
        } else if let number = try? await item.load(.numberValue) {
            text = number.stringValue
        } else {
            text = nil
        }
        guard let value = text?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty else { return }
        tags.fill(field, with: value)
    }

    /// `SongID.fileFingerprint`: the size and a hash of the first and last 256 KB. Nil when it can't be read.
    public static func fingerprint(of url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let size = try? handle.seekToEnd(), size > 0 else { return nil }
        let sample = UInt64(SongID.fingerprintSampleByteCount)
        do {
            try handle.seek(toOffset: 0)
            if size <= sample * 2 {
                let all = try handle.readToEnd() ?? Data()
                return SongID.fileFingerprint(byteCount: Int(size), head: all, tail: [])
            }
            let head = try handle.read(upToCount: Int(sample)) ?? Data()
            try handle.seek(toOffset: size - sample)
            let tail = try handle.read(upToCount: Int(sample)) ?? Data()
            return SongID.fileFingerprint(byteCount: Int(size), head: head, tail: tail)
        } catch {
            return nil
        }
    }
}
