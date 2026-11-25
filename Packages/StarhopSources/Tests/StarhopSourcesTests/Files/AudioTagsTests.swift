import AVFoundation
import Foundation
import StarhopCore
import Testing
@testable import StarhopSources

@Suite("Music files and their tags")
struct AudioTagsTests {
    let date = Date(timeIntervalSince1970: 1_794_000_000)

    @Test("AVFoundation's identifiers name the fields")
    func identifiers() {
        #expect(AudioTags.field(forIdentifier: "id3/TIT2") == .title)
        #expect(AudioTags.field(forIdentifier: "id3/TPE1") == .artist)
        #expect(AudioTags.field(forIdentifier: "id3/TBPM") == .bpm)
        #expect(AudioTags.field(forIdentifier: "id3/TKEY") == .key)
        #expect(AudioTags.field(forIdentifier: "id3/TSRC") == .isrc)
        #expect(AudioTags.field(forIdentifier: "id3/COMM") == .comment)
        #expect(AudioTags.field(forIdentifier: "itsk/tmpo") == .bpm)
        #expect(AudioTags.field(forIdentifier: "itsk/%A9nam") == .title)
        #expect(AudioTags.field(forIdentifier: "itsk/%A9ART") == .artist)
        #expect(AudioTags.field(forIdentifier: "itsk/%A9cmt") == .comment)
        #expect(AudioTags.field(forIdentifier: "itlk/com.apple.iTunes:initialkey") == .key)
        #expect(AudioTags.field(forIdentifier: "itlk/com.apple.iTunes.ISRC") == .isrc)
        #expect(AudioTags.field(forIdentifier: "key/INITIALKEY") == .key)
        #expect(AudioTags.field(forIdentifier: "key/BPM") == .bpm)
        #expect(AudioTags.field(forIdentifier: "common/title") == .title)
        #expect(AudioTags.field(forIdentifier: "id3/APIC") == nil)
    }

    @Test("Bare tags are tier 3, and every key notation reads")
    func bareTags() {
        for (text, key) in [("Am", "Am"), ("8A", "Am"), ("1m", "Am"), ("F#m", "F#m"), ("Gb", "Gb")] {
            let track = AudioTags(title: "T", bpm: "124", key: text).track(id: "f0", fileName: "t.mp3", fingerprint: nil, at: date)
            #expect(track.key?.value == Camelot.parseKey(key), "\(text)")
            #expect(track.key?.source == .fileTags)
            #expect(track.bpm?.value == 124)
            #expect(track.bpm?.source == .fileTags)
        }
        let odd = AudioTags(title: "T", bpm: "0", key: "none").track(id: "f0", fileName: "t.mp3", fingerprint: nil, at: date)
        #expect(odd.bpm == nil)
        #expect(odd.key == nil)
    }

    @Test("Mixed In Key's comment, when it agrees with the key tag, makes both tier 1")
    func mixedInKey() {
        let tags = AudioTags(title: "T", bpm: "126", key: "8A", comments: ["8A - 126"])
        let track = tags.track(id: "f0", fileName: "t.mp3", fingerprint: nil, at: date)
        #expect(track.key?.source == .mixedInKey)
        #expect(track.bpm?.source == .mixedInKey)
        #expect(track.bpm?.value == 126)

        // A comment that disagrees with the key tag isn't trusted.
        let disagreeing = AudioTags(title: "T", bpm: "126", key: "5A", comments: ["8A - 126"])
            .track(id: "f0", fileName: "t.mp3", fingerprint: nil, at: date)
        #expect(disagreeing.key?.source == .fileTags)
        #expect(disagreeing.key?.value == Camelot.parseKey("5A"))

        // The comment alone, with energy instead of BPM.
        let energy = AudioTags(title: "T", comments: ["hello", "11B - Energy 7"]).track(id: "f0", fileName: "t.mp3", fingerprint: nil, at: date)
        #expect(energy.key?.value == Camelot.parseKey("11B"))
        #expect(energy.key?.source == .mixedInKey)
        #expect(energy.bpm == nil)

        #expect(AudioTags.mixedInKeyComment("Recorded live - 2019") == nil)
        #expect(AudioTags.mixedInKeyComment("08A - 125.5")?.bpm == 125.5)
    }

    @Test("Serato's Autotags frame gives the BPM, tier 1, with the key tag beside it")
    func serato() {
        let body = Data([0x01, 0x01] + Array("127.98".utf8) + [0] + Array("-3.123".utf8) + [0] + Array("0.000".utf8) + [0])
        #expect(AudioTags.seratoBPM(body) == 127.98)
        let framed = Data([0x00] + Array("application/octet-stream".utf8) + [0, 0] + Array("Serato Autotags".utf8) + [0]) + body
        #expect(AudioTags.seratoBPM(framed) == 127.98)
        #expect(AudioTags.seratoBPM(Data([0x02, 0x01, 0x31])) == nil)

        let track = AudioTags(title: "T", bpm: "128", key: "Am", seratoAutotags: body).track(id: "f0", fileName: "t.mp3", fingerprint: nil, at: date)
        #expect(track.bpm?.value == 127.98)
        #expect(track.bpm?.source == .serato)
        #expect(track.key?.source == .serato)
    }

    @Test("A length no file has is no length, and never traps: infinity, nan, 1e300 seconds, a negative")
    func hugeDurations() {
        for seconds in [Double.infinity, -.infinity, .nan, 1e300, 1e16, 3_000_000, -4, 0] {
            let track = AudioTags(title: "T", duration: seconds).track(id: "f0", fileName: "t.wav", fingerprint: "1-a", at: date)
            #expect(track.durationMs == nil, "\(seconds)")
        }
        // Up to the cap (the 32-bit milliseconds djay's and rekordbox's lengths share) it's kept.
        let longest = AudioTags(title: "T", duration: Double(Int32.max) / 1000).track(id: "f0", fileName: "t.wav", fingerprint: "1-a", at: date)
        #expect(longest.durationMs == Int(Int32.max))
        let ordinary = AudioTags(title: "T", duration: 201.4).track(id: "f0", fileName: "t.wav", fingerprint: "1-a", at: date)
        #expect(ordinary.durationMs == 201_400)
    }

    @Test("A file with no title takes its file name; its ID is its ISRC, else its fingerprint")
    func identity() {
        let untitled = AudioTags(isrc: "qz-abc-26-00001", duration: 201.4).track(id: "f0", fileName: "Lantern Road (Edit).mp3", fingerprint: "1234-abcd", at: date)
        #expect(untitled.title == "Lantern Road (Edit)")
        #expect(untitled.fallbackSongID == "isrc:QZABC2600001")
        #expect(untitled.durationMs == 201_400)
        #expect(untitled.durationSource == .file)
        #expect(untitled.refs.fileFingerprint == "1234-abcd")
        let file = AudioTags(title: "Low Tide").track(id: "f1", fileName: "x.wav", fingerprint: "99-ff", at: date)
        #expect(file.fallbackSongID == "file:99-ff")
    }

    // MARK: - Real files

    @Test("An MP4 file's iTunes tags read through AVFoundation, and the audio isn't touched")
    func mp4File() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-tags-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Lantern Road.m4a")
        try await SilentAudio.writeM4A(to: url, metadata: [
            SilentAudio.item(.iTunesMetadataSongName, "Lantern Road" as NSString),
            SilentAudio.item(.iTunesMetadataArtist, "Mira Vale" as NSString),
            SilentAudio.item(.iTunesMetadataAlbum, "Night Bus" as NSString),
            SilentAudio.item(.iTunesMetadataBeatsPerMin, 124 as NSNumber),
            SilentAudio.item(.iTunesMetadataUserComment, "8A - 124" as NSString),
        ])
        let before = try Data(contentsOf: url)
        let batch = try await AudioFileReader().read([url, url], at: date)
        #expect(batch.source == .audioFiles)
        #expect(batch.tracks.count == 1)
        let track = try #require(batch.tracks.first)
        #expect(track.title == "Lantern Road")
        #expect(track.artist == "Mira Vale")
        #expect(track.album == "Night Bus")
        #expect(track.bpm?.value == 124)
        #expect(track.bpm?.source == .mixedInKey)
        #expect(track.key?.value == Camelot.parseKey("8A"))
        #expect((track.durationMs ?? 0) > 500)
        #expect(SongID.scheme(of: track.fallbackSongID) == .file)
        #expect(try Data(contentsOf: url) == before)
    }

    @Test("An MP3 file's ID3 tags (TIT2, TPE1, TBPM, TKEY, TSRC, COMM) read through AVFoundation")
    func mp3File() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-tags-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "paper-comets.mp3")
        try SilentAudio.mp3(frames: [
            ("TIT2", "Paper Comets"), ("TPE1", "Odd Harbour"), ("TBPM", "126"), ("TKEY", "F#m"), ("TSRC", "QZABC2600001"),
        ], comment: "11A - 126").write(to: url)
        let track = try #require(await AudioFileReader().read(url, id: "f0", at: date))
        #expect(track.title == "Paper Comets")
        #expect(track.artist == "Odd Harbour")
        #expect(track.isrc == "QZABC2600001")
        #expect(track.fallbackSongID == "isrc:QZABC2600001")
        #expect(track.key?.value == MusicalKey(tonic: 6, mode: .minor))
        // 11A is F#m: Mixed In Key's comment agrees, so both are tier 1.
        #expect(track.key?.source == .mixedInKey)
        #expect(track.bpm?.value == 126)
        #expect(track.bpm?.source == .mixedInKey)
    }

    @Test("A file that isn't audio is skipped; none at all is an error")
    func notAudio() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-tags-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "notes.mp3")
        try Data("not audio at all".utf8).write(to: url)
        await #expect(throws: AudioFileError.noAudio) {
            try await AudioFileReader().read([url], at: date)
        }
        #expect(AudioFileReader.isAudio(URL(fileURLWithPath: "/x/Song.FLAC")))
        #expect(AudioFileReader.isAudio(URL(fileURLWithPath: "/x/Song.aiff")))
        #expect(!AudioFileReader.isAudio(URL(fileURLWithPath: "/x/list.csv")))
    }
}

/// Writes short silent files with tags, for the reader's tests.
enum SilentAudio {
    /// An ID3v2.3 tag with these text frames and a comment, then about a second of silent MPEG-1 Layer III
    /// frames (128 kbps, 44.1 kHz, mono).
    static func mp3(frames: [(String, String)], comment: String?) -> Data {
        func frame(_ id: String, _ body: [UInt8]) -> [UInt8] {
            let size = UInt32(body.count)
            return Array(id.utf8) + [UInt8(size >> 24), UInt8(size >> 16 & 0xFF), UInt8(size >> 8 & 0xFF), UInt8(size & 0xFF), 0, 0] + body
        }
        var tag: [UInt8] = []
        for (id, text) in frames {
            tag += frame(id, [0] + Array(text.utf8))
        }
        if let comment {
            tag += frame("COMM", [0] + Array("eng".utf8) + [0] + Array(comment.utf8))
        }
        let size = tag.count
        let syncsafe = [UInt8(size >> 21 & 0x7F), UInt8(size >> 14 & 0x7F), UInt8(size >> 7 & 0x7F), UInt8(size & 0x7F)]
        var bytes: [UInt8] = Array("ID3".utf8) + [3, 0, 0] + syncsafe + tag
        let audioFrame: [UInt8] = [0xFF, 0xFB, 0x90, 0xC4] + [UInt8](repeating: 0, count: 413)
        for _ in 0..<40 { bytes += audioFrame }
        return Data(bytes)
    }

    static func item(_ identifier: AVMetadataIdentifier, _ value: any NSCopying & NSObjectProtocol) -> AVMetadataItem {
        let item = AVMutableMetadataItem()
        item.identifier = identifier
        item.value = value
        return item
    }

    static func writeM4A(to url: URL, metadata: [AVMetadataItem], seconds: Double = 1) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .m4a)
        writer.metadata = metadata
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 44_100, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000,
        ]
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
        writer.add(input)
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        let rate = 44_100
        let frames = Int(Double(rate) * seconds)
        var format = AudioStreamBasicDescription(
            mSampleRate: Double(rate), mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked, mBytesPerPacket: 2, mFramesPerPacket: 1,
            mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0
        )
        var description: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(
            allocator: nil, asbd: &format, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil,
            formatDescriptionOut: &description
        )
        let chunk = 4_096
        var written = 0
        while written < frames {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            let count = min(chunk, frames - written)
            var block: CMBlockBuffer?
            CMBlockBufferCreateWithMemoryBlock(
                allocator: nil, memoryBlock: nil, blockLength: count * 2, blockAllocator: nil, customBlockSource: nil,
                offsetToData: 0, dataLength: count * 2, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block
            )
            guard let block else { break }
            CMBlockBufferFillDataBytes(with: 0, blockBuffer: block, offsetIntoDestination: 0, dataLength: count * 2)
            var sample: CMSampleBuffer?
            CMAudioSampleBufferCreateReadyWithPacketDescriptions(
                allocator: nil, dataBuffer: block, formatDescription: description!, sampleCount: count,
                presentationTimeStamp: CMTime(value: CMTimeValue(written), timescale: CMTimeScale(rate)),
                packetDescriptions: nil, sampleBufferOut: &sample
            )
            if let sample { input.append(sample) }
            written += count
        }
        input.markAsFinished()
        await writer.finishWriting()
        if writer.status != .completed { throw writer.error ?? CocoaError(.fileWriteUnknown) }
    }
}
