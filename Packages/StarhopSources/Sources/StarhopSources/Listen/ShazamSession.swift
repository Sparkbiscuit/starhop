#if canImport(ShazamKit)
import AVFoundation
import Foundation
import ShazamKit

/// Listen's real session: ShazamKit's `SHManagedSession`, which records from the microphone and matches by
/// itself (docs/research/platform-facts.md, 4). ShazamKit is an App Service on the App ID, not an
/// entitlement; the microphone needs `NSMicrophoneUsageDescription`, and on the Mac the sandbox's audio
/// input (project.yml).
public final class ShazamSession: ListeningSession {
    private let session = SHManagedSession()

    public init() {}

    /// Warms the recogniser so the first answer comes sooner.
    public func prepare() async {
        await session.prepare()
    }

    public func result() async -> ListeningSessionResult {
        switch await session.result() {
        case let .match(match):
            guard let item = match.mediaItems.first else { return .noMatch }
            return .match(Self.heard(item))
        case .noMatch:
            return .noMatch
        case let .error(error, _):
            return SongListener.isOffline(error) ? .offline : .failed
        }
    }

    public func cancel() {
        session.cancel()
    }

    static func heard(_ item: SHMatchedMediaItem) -> HeardMatch {
        HeardMatch(
            title: item.title ?? "", artist: item.artist ?? "", appleMusicID: item.appleMusicID, isrc: item.isrc,
            appleMusicURL: item.appleMusicURL, artworkURL: item.artworkURL, shazamID: item.shazamID,
            frequencySkew: item.frequencySkew, confidence: item.confidence
        )
    }
}

/// The microphone's permission, as the system keeps it: AVAudioApplication on iPhone and iPad, the capture
/// device's on the Mac.
public struct SystemMicrophone: MicrophonePermission {
    public init() {}

    public func status() -> MicrophoneStatus {
        #if os(iOS)
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .allowed
        case .denied: .denied
        case .undetermined: .undetermined
        @unknown default: .denied
        }
        #else
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: .allowed
        case .denied, .restricted: .denied
        case .notDetermined: .undetermined
        @unknown default: .denied
        }
        #endif
    }

    public func request() async -> Bool {
        #if os(iOS)
        await AVAudioApplication.requestRecordPermission()
        #else
        await AVCaptureDevice.requestAccess(for: .audio)
        #endif
    }

    /// Whether there's a microphone to listen with: always on iPhone and iPad; on the Mac, any audio input
    /// (a Mac mini or Mac Studio may have none).
    public static var hasMicrophone: Bool {
        #if os(iOS)
        true
        #else
        AVCaptureDevice.default(for: .audio) != nil
        #endif
    }
}
#endif
