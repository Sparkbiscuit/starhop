import AudioToolbox
import Foundation

/// Why a clip didn't decode.
public enum PreviewDecodeError: Error, Sendable, Hashable {
    /// AudioToolbox couldn't read it as audio (the OSStatus).
    case unreadable(Int32)
    /// It read, but held no samples.
    case empty
}

/// Decoded audio: up to two channels of Float samples, -1 to 1.
public struct DecodedAudio: Sendable {
    public var channels: [[Float]]
    public var sampleRate: Double

    public init(channels: [[Float]], sampleRate: Double) {
        self.channels = channels
        self.sampleRate = sampleRate
    }

    public var duration: Double {
        sampleRate > 0 ? Double(channels.first?.count ?? 0) / sampleRate : 0
    }
}

/// Decodes a compressed clip (an Apple preview's AAC in MP4, or MP3, WAV, AIFF, CAF) entirely in memory:
/// AudioToolbox reads the bytes through callbacks, so nothing touches the disk. Previews are streamed
/// only, never stored (docs/spec/legal.md).
public enum PreviewDecoder {
    /// The most audio decoded, in seconds: a preview is 30; anything longer is cut, as the analyzer only
    /// needs a clip.
    public static let maxSeconds = 45.0

    public static func decode(_ data: Data, maxSeconds: Double = maxSeconds) throws -> DecodedAudio {
        let source = MemorySource(data)
        return try withExtendedLifetime(source) {
            try decode(Unmanaged.passUnretained(source).toOpaque(), maxSeconds: maxSeconds)
        }
    }

    /// Decodes from `context`, a `MemorySource` the caller keeps alive.
    private static func decode(_ context: UnsafeMutableRawPointer, maxSeconds: Double) throws -> DecodedAudio {
        var fileID: AudioFileID?
        var status = AudioFileOpenWithCallbacks(context, memoryRead, nil, memorySize, nil, 0, &fileID)
        guard status == noErr, let fileID else { throw PreviewDecodeError.unreadable(status) }
        defer { AudioFileClose(fileID) }

        var extFile: ExtAudioFileRef?
        status = ExtAudioFileWrapAudioFileID(fileID, false, &extFile)
        guard status == noErr, let extFile else { throw PreviewDecodeError.unreadable(status) }
        defer { ExtAudioFileDispose(extFile) }

        var fileFormat = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        status = ExtAudioFileGetProperty(extFile, kExtAudioFileProperty_FileDataFormat, &size, &fileFormat)
        guard status == noErr, fileFormat.mSampleRate > 0 else { throw PreviewDecodeError.unreadable(status) }

        let channelCount = fileFormat.mChannelsPerFrame >= 2 ? 2 : 1
        let sampleRate = fileFormat.mSampleRate
        // Interleaved 32-bit float at the file's own rate.
        var client = AudioStreamBasicDescription(
            mSampleRate: sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: UInt32(4 * channelCount),
            mFramesPerPacket: 1,
            mBytesPerFrame: UInt32(4 * channelCount),
            mChannelsPerFrame: UInt32(channelCount),
            mBitsPerChannel: 32,
            mReserved: 0
        )
        if fileFormat.mChannelsPerFrame > 2 {
            // Let the converter mix down rather than read the first two of many channels.
            client.mChannelsPerFrame = 2
        }
        status = ExtAudioFileSetProperty(
            extFile, kExtAudioFileProperty_ClientDataFormat, UInt32(MemoryLayout<AudioStreamBasicDescription>.size), &client
        )
        guard status == noErr else { throw PreviewDecodeError.unreadable(status) }

        let maxFrames = Int(maxSeconds * sampleRate)
        let chunk = 8192
        var interleaved = [Float]()
        interleaved.reserveCapacity(min(maxFrames, Int(31 * sampleRate)) * channelCount)
        var buffer = [Float](repeating: 0, count: chunk * channelCount)
        var frames = 0
        while frames < maxFrames {
            var read = UInt32(min(chunk, maxFrames - frames))
            status = buffer.withUnsafeMutableBytes { raw in
                var list = AudioBufferList(
                    mNumberBuffers: 1,
                    mBuffers: AudioBuffer(mNumberChannels: UInt32(channelCount), mDataByteSize: UInt32(raw.count), mData: raw.baseAddress)
                )
                return ExtAudioFileRead(extFile, &read, &list)
            }
            guard status == noErr else { throw PreviewDecodeError.unreadable(status) }
            if read == 0 { break }
            interleaved.append(contentsOf: buffer[0..<(Int(read) * channelCount)])
            frames += Int(read)
        }
        guard frames > 0 else { throw PreviewDecodeError.empty }

        var channels = [[Float]](repeating: [Float](repeating: 0, count: frames), count: channelCount)
        for c in 0..<channelCount {
            channels[c].withUnsafeMutableBufferPointer { out in
                interleaved.withUnsafeBufferPointer { src in
                    for i in 0..<frames { out[i] = src[i * channelCount + c] }
                }
            }
        }
        return DecodedAudio(channels: channels, sampleRate: sampleRate)
    }
}

/// The bytes AudioToolbox reads from, by callback.
private final class MemorySource {
    let data: Data

    init(_ data: Data) {
        self.data = data
    }
}

private func memoryRead(
    _ clientData: UnsafeMutableRawPointer, _ position: Int64, _ requestCount: UInt32,
    _ buffer: UnsafeMutableRawPointer, _ actualCount: UnsafeMutablePointer<UInt32>
) -> OSStatus {
    let source = Unmanaged<MemorySource>.fromOpaque(clientData).takeUnretainedValue()
    let count = source.data.count
    guard position >= 0 else {
        actualCount.pointee = 0
        return OSStatus(kAudioFilePositionError)
    }
    guard position < Int64(count) else {
        actualCount.pointee = 0
        return noErr
    }
    let start = Int(position)
    let length = min(Int(requestCount), count - start)
    source.data.withUnsafeBytes { bytes in
        buffer.copyMemory(from: bytes.baseAddress! + start, byteCount: length)
    }
    actualCount.pointee = UInt32(length)
    return noErr
}

private func memorySize(_ clientData: UnsafeMutableRawPointer) -> Int64 {
    Int64(Unmanaged<MemorySource>.fromOpaque(clientData).takeUnretainedValue().data.count)
}
