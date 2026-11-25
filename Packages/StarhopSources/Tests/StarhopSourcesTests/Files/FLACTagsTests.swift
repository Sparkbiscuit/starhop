import AVFoundation
import Foundation
import StarhopCore
import Testing
@testable import StarhopSources

/// Writes short FLAC files for the reader's tests: the STREAMINFO block and audio frames of half a second of
/// silence (8 kHz, mono, made once with ffmpeg and kept here as base64), with whatever metadata blocks and
/// ID3v2 tag a test wants around them. No tool is needed to run the tests.
extension SilentAudio {
    /// STREAMINFO's 34 bytes: 4,096-sample blocks, 8,000 Hz, one channel, 16 bits, 4,000 samples.
    private static let streamInfo = Data(base64Encoded: "AkACQAAACwAADQH0APAAAA+gWBASScdrc1vXTOUwKwCTFw==") ?? Data()
    /// The audio: a few frames of silence.
    private static let frames = Data(base64Encoded: "//gkCADKAAAAznb/+CQIAc0AAACiDv/4JAgCxAAAABaG//gkCAPDAAAAev7/+CQIBNYAAAD/k//4JAgF0QAAAJPr//h0CAYCH58AAACUiQ==") ?? Data()

    /// A FLAC file: an optional ID3v2.3 tag with a title in front, "fLaC", STREAMINFO, any `before` blocks
    /// (type and body), then a Vorbis comment block of `comments` ("NAME=value") after a vendor string.
    static func flac(comments: [String], id3Title: String? = nil, before: [(type: UInt8, body: Data)] = []) -> Data {
        func block(_ type: UInt8, _ body: Data, last: Bool) -> Data {
            let size = body.count
            return Data([type | (last ? 0x80 : 0), UInt8(size >> 16 & 0xFF), UInt8(size >> 8 & 0xFF), UInt8(size & 0xFF)]) + body
        }
        func little(_ value: Int) -> Data {
            Data([UInt8(value & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value >> 16 & 0xFF), UInt8(value >> 24 & 0xFF)])
        }
        var vorbis = little(7) + Data("starhop".utf8) + little(comments.count)
        for comment in comments {
            vorbis += little(comment.utf8.count) + Data(comment.utf8)
        }
        var file = Data()
        if let id3Title {
            let body = Data([0]) + Data(id3Title.utf8)
            let size = body.count
            let frame = Data("TIT2".utf8) + Data([UInt8(size >> 24), UInt8(size >> 16 & 0xFF), UInt8(size >> 8 & 0xFF), UInt8(size & 0xFF), 0, 0]) + body
            let tag = frame.count
            file += Data("ID3".utf8) + Data([3, 0, 0, UInt8(tag >> 21 & 0x7F), UInt8(tag >> 14 & 0x7F), UInt8(tag >> 7 & 0x7F), UInt8(tag & 0x7F)]) + frame
        }
        file += Data("fLaC".utf8) + block(0, streamInfo, last: false)
        for extra in before {
            file += block(extra.type, extra.body, last: false)
        }
        file += block(4, vorbis, last: true) + frames
        return file
    }

    /// A folder of its own under the repository's `build/`, for files a test makes with another tool.
    static func scratchFolder(_ name: String, file: StaticString = #filePath) throws -> URL {
        var root = URL(fileURLWithPath: "\(file)")
        for _ in 0..<6 { root.deleteLastPathComponent() }
        let folder = root.appending(path: "build/test-files/\(name)-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}

@Suite("FLAC tags: Vorbis comments read straight from the file")
struct FLACTagsTests {
    let date = Date(timeIntervalSince1970: 1_794_000_000)

    private func write(_ data: Data, as name: String = "Lantern Road.flac") throws -> (url: URL, cleanup: () -> Void) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "starhop-flac-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name)
        try data.write(to: url)
        return (url, { try? FileManager.default.removeItem(at: folder) })
    }

    // MARK: - The format

    @Test("The comments, in the case they were written, and the length from STREAMINFO")
    func commentsAndLength() throws {
        let data = SilentAudio.flac(comments: ["TITLE=Lantern Road", "artist=Mira Vale", "BPM=124", "INITIALKEY=8A", "KEY=Am", "no equals sign", "=empty name"])
        let metadata = try #require(FLACMetadata(data: data))
        #expect(metadata.comments.map(\.name) == ["TITLE", "artist", "BPM", "INITIALKEY", "KEY"])
        #expect(metadata.comments.map(\.value) == ["Lantern Road", "Mira Vale", "124", "8A", "Am"])
        #expect(abs(try #require(metadata.duration) - 0.5) < 0.001)
    }

    @Test("Other blocks in between, and ID3v2 tags in front, are walked past; a value keeps its own equals signs")
    func walksPast() throws {
        let picture = Data(repeating: 0xAB, count: 5_000)
        let padded = SilentAudio.flac(comments: ["COMMENT=8A - 124 = house"], id3Title: "Id3 Title", before: [(6, picture), (1, Data(count: 300))])
        let metadata = try #require(FLACMetadata(data: padded))
        #expect(metadata.comments == [FLACMetadata.Comment(name: "COMMENT", value: "8A - 124 = house")])
        #expect(metadata.duration != nil)
        // Accented text is UTF-8.
        let accented = try #require(FLACMetadata(data: SilentAudio.flac(comments: ["ARTIST=Röyksopp", "TITLE=Straße"])))
        #expect(accented.comments.map(\.value) == ["Röyksopp", "Straße"])
    }

    @Test("Anything that isn't a FLAC, a cut one, and lengths that lie read as nothing and never trap")
    func damaged() throws {
        #expect(FLACMetadata(data: Data()) == nil)
        #expect(FLACMetadata(data: Data("RIFF....WAVEfmt ".utf8)) == nil)
        #expect(FLACMetadata(data: Data("ID3".utf8) + Data([3, 0, 0, 0x7F, 0x7F, 0x7F, 0x7F]) + Data(count: 20)) == nil)
        // Not syncsafe: a size byte over 0x7F.
        #expect(FLACMetadata(data: Data("ID3".utf8) + Data([3, 0, 0, 0xFF, 0xFF, 0xFF, 0xFF]) + Data(count: 20)) == nil)
        let good = SilentAudio.flac(comments: ["BPM=124"])
        for length in [4, 5, 10, 38, 45, 60] {
            _ = FLACMetadata(data: good.prefix(length))
        }
        // A comment block whose count and lengths claim far more than the block holds.
        var liar = Data("fLaC".utf8) + Data([0x84, 0, 0, 20])
        liar += Data([0xFF, 0xFF, 0xFF, 0x7F]) + Data(count: 16)
        #expect(FLACMetadata(data: liar) == nil)
        var count = Data("fLaC".utf8) + Data([0x84, 0, 0, 16])
        count += Data([0, 0, 0, 0, 0xFF, 0xFF, 0xFF, 0x7F, 0xFF, 0xFF, 0xFF, 0x7F])
        count += Data(count: 4)
        #expect(FLACMetadata(data: count) == nil)
        // A block that runs past the file's end.
        #expect(FLACMetadata(data: Data("fLaC".utf8) + Data([0x84, 0xFF, 0xFF, 0xFF]) + Data(count: 8)) == nil)
    }

    // MARK: - Through the reader

    @Test("A FLAC's Vorbis comments give its title, artist, album, BPM, key and ISRC")
    func plainFLAC() async throws {
        let data = SilentAudio.flac(comments: [
            "TITLE=Lantern Road", "ARTIST=Mira Vale", "ALBUM=Night Bus", "BPM=124", "INITIALKEY=8A", "ISRC=QZABC2600001", "GENRE=House",
        ])
        let (url, cleanup) = try write(data)
        defer { cleanup() }
        let track = try #require(await AudioFileReader().read(url, id: "f0", at: date))
        #expect(track.title == "Lantern Road")
        #expect(track.artist == "Mira Vale")
        #expect(track.album == "Night Bus")
        #expect(track.genre == "House")
        #expect(track.isrc == "QZABC2600001")
        #expect(track.bpm?.value == 124)
        #expect(track.key?.value == Camelot.parseKey("8A"))
        #expect(track.key?.source == .fileTags)
        #expect((track.durationMs ?? 0) > 400)
    }

    @Test("An ID3v2 tag in front hid the Vorbis comments from AVFoundation: the BPM and key still come through")
    func id3InFront() async throws {
        let data = SilentAudio.flac(
            comments: ["TITLE=Lantern Road", "BPM=126", "KEY=F#m", "COMMENT=11A - 126", "ISRC=QZABC2600002"], id3Title: "Id3 Title"
        )
        let (url, cleanup) = try write(data)
        defer { cleanup() }
        let track = try #require(await AudioFileReader().read(url, id: "f0", at: date))
        // The tag AVFoundation shows keeps what it has; the comments fill the rest.
        #expect(track.title == "Id3 Title")
        #expect(track.bpm?.value == 126)
        #expect(track.isrc == "QZABC2600002")
        // 11A is F#m: Mixed In Key's comment agrees with KEY, so both are tier 1.
        #expect(track.key?.value == MusicalKey(tonic: 6, mode: .minor))
        #expect(track.key?.source == .mixedInKey)
        #expect(track.bpm?.source == .mixedInKey)
    }

    @Test("Names are compared without case, KEY is a key, TBPM and TEMPO are a BPM, and the first of a field wins")
    func names() {
        var tags = AudioTags()
        tags.fill(from: FLACMetadata(data: SilentAudio.flac(comments: [
            "tbpm=127.5", "TEMPO=90", "Key=Gb", "initialkey=9B", "Title= Spaced ", "COMMENT=hello", "DESCRIPTION=hello", "DISCNUMBER=1",
        ]))!)
        #expect(tags.bpm == "127.5")
        #expect(tags.key == "Gb")
        #expect(tags.title == "Spaced")
        #expect(tags.comments == ["hello"])
        // What AVFoundation already gave stays; the length is only filled when it gave none.
        var filled = AudioTags(title: "Kept", duration: 3)
        filled.fill(from: FLACMetadata(data: SilentAudio.flac(comments: ["TITLE=Other", "BPM=124"]))!)
        #expect(filled.title == "Kept")
        #expect(filled.bpm == "124")
        #expect(filled.duration == 3)
        var bare = AudioTags()
        bare.fill(from: FLACMetadata(data: SilentAudio.flac(comments: []))!)
        #expect(abs((bare.duration ?? 0) - 0.5) < 0.001)
    }

    /// ffmpeg is only on some Macs; the test says so by not running where it isn't.
    static let ffmpeg = "/opt/homebrew/bin/ffmpeg"

    @Test("A FLAC made by ffmpeg with -metadata reads, with and without an ID3v2 tag in front",
          .enabled(if: FileManager.default.isExecutableFile(atPath: FLACTagsTests.ffmpeg)))
    func ffmpegFLAC() async throws {
        let folder = try SilentAudio.scratchFolder("flac")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Lantern Road.flac")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: Self.ffmpeg)
        process.arguments = [
            "-hide_banner", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "sine=frequency=440:duration=1.5:sample_rate=44100",
            "-ac", "2", "-metadata", "TITLE=Lantern Road", "-metadata", "ARTIST=Mira Vale", "-metadata", "BPM=124",
            "-metadata", "INITIALKEY=8A", "-metadata", "KEY=Am", "-metadata", "ISRC=QZABC2600001", url.path,
        ]
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "ffmpeg couldn't write the FLAC")

        let plain = try #require(await AudioFileReader().read(url, id: "f0", at: date))
        #expect(plain.title == "Lantern Road")
        #expect(plain.artist == "Mira Vale")
        #expect(plain.bpm?.value == 124)
        #expect(plain.key?.value == Camelot.parseKey("8A"))
        #expect(plain.isrc == "QZABC2600001")
        #expect(abs(Double(plain.durationMs ?? 0) - 1500) < 50)

        // The same file with an ID3v2 tag stuck on the front, as some taggers leave them.
        let tag = Data("TIT2".utf8) + Data([0, 0, 0, 10, 0, 0, 0]) + Data("Id3 Title".utf8)
        let prefixed = Data("ID3".utf8) + Data([3, 0, 0, 0, 0, 0, UInt8(tag.count)]) + tag + (try Data(contentsOf: url))
        let withID3 = folder.appending(path: "Prefixed.flac")
        try prefixed.write(to: withID3)
        let hidden = try #require(await AudioFileReader().read(withID3, id: "f1", at: date))
        #expect(hidden.bpm?.value == 124)
        #expect(hidden.key?.value == Camelot.parseKey("8A"))
        #expect(hidden.isrc == "QZABC2600001")
    }
}
