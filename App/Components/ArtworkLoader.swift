import CoreGraphics
import Foundation
import ImageIO

/// Loads album artwork through a `URLCache` (memory and disk, in Caches), so a cover fetched once shows
/// at once next time, and keeps decoded images in memory for the current run. Artwork only: previews are
/// streamed and never cached (docs/spec/legal.md).
@MainActor
final class ArtworkLoader {
    static let shared = ArtworkLoader()

    /// A decoded image. `CGImage` is immutable, so it's safe to hand between threads.
    struct Decoded: @unchecked Sendable {
        let image: CGImage
    }

    private final class Box {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }

    private let session: URLSession
    private let decoded = NSCache<NSURL, Box>()
    private var inFlight: [URL: Task<Decoded?, Never>] = [:]

    private init() {
        let configuration = URLSessionConfiguration.default
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appending(path: "Artwork", directoryHint: .isDirectory)
        configuration.urlCache = URLCache(memoryCapacity: 24 << 20, diskCapacity: 256 << 20, directory: folder)
        configuration.requestCachePolicy = .returnCacheDataElseLoad
        session = URLSession(configuration: configuration)
        decoded.countLimit = 300
    }

    /// The artwork URL for a template with `{w}` and `{h}` at `points` × `scale`, rounded up to the next
    /// 100px so nearby sizes share one cached file. Nil for a missing or broken template.
    nonisolated static func url(template: String?, points: CGFloat, scale: CGFloat) -> URL? {
        guard let template, !template.isEmpty else { return nil }
        let pixels = max(100, Int((points * scale / 100).rounded(.up)) * 100)
        let filled = template
            .replacingOccurrences(of: "{w}", with: String(pixels))
            .replacingOccurrences(of: "{h}", with: String(pixels))
            .replacingOccurrences(of: "{f}", with: "jpg")
        return URL(string: filled)
    }

    /// The image if it's already decoded this run.
    func cachedImage(for url: URL) -> CGImage? {
        decoded.object(forKey: url as NSURL)?.image
    }

    /// Fetches (through the URL cache) and decodes the image. Concurrent requests for one URL share a load.
    func image(for url: URL) async -> CGImage? {
        if let image = cachedImage(for: url) { return image }
        let task = inFlight[url] ?? Task { [session] in await Self.fetch(url, session: session) }
        inFlight[url] = task
        let result = await task.value
        inFlight[url] = nil
        if let result {
            decoded.setObject(Box(result.image), forKey: url as NSURL)
        }
        return result?.image
    }

    @concurrent
    private nonisolated static func fetch(_ url: URL, session: URLSession) async -> Decoded? {
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
        else { return nil }
        return Decoded(image: image)
    }
}
