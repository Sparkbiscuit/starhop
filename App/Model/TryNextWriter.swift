import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import os
import StarhopCore
import UniformTypeIdentifiers
import WidgetKit

/// Keeps the Try Next widget's pairs in step with the library (docs/design/widgets.md, Afternoon rulings,
/// b): whenever the songs or transitions change, a couple of seconds after the last change, it picks up to
/// seven untried pairs (`TryNextPicks`), writes them with each song's art at 120pt into the App Group
/// (`TryNextStore`), and asks WidgetKit to read them again. The widget only reads.
///
/// The pair showing today stays today's when the pairs are written again, as long as it's still untried:
/// a new one arrives at 6am, not in between.
///
/// One per app, shared by every window; `start()` is idempotent. Debug builds with `-StarhopScratch` leave
/// the snapshot alone (the Mac's Debug build shares the App Group with the TestFlight app), and
/// `-StarhopTryNext noLibrary|reading|allTried` writes that empty state instead of the pairs, for shots.
@MainActor
final class TryNextWriter {
    private let library: LibraryModel
    private var watcher: Task<Void, Never>?

    private static let log = Logger(subsystem: "com.christoforakis.starhop", category: "TryNext")
    /// The art's size in the group: 120pt at 2x, enough for the medium widget's 52pt at 3x.
    private static let artPixels = 240

    init(library: LibraryModel) {
        self.library = library
    }

    func start() {
        // Never the sample sky's library (App/Sample/SampleSky.swift): only the person's is ever given here.
        guard watcher == nil, !library.isSample else { return }
        #if DEBUG
        if DebugFlags.isScratch { return }
        #endif
        guard TryNextStore.folder != nil else {
            Self.log.error("No App Group container, so no Try Next widget")
            return
        }
        watcher = Task { [library] in
            await library.open()
            for await _ in Observations({ library.revision }) {
                guard library.phase == .ready else { continue }
                // Imports and analysis change the library many times a second; the last change wins.
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { return }
                await self.write()
            }
        }
    }

    // MARK: - Writing

    private func write() async {
        let songs = library.songs.filter { !$0.isDeleted }
        let snapshot: TryNextSnapshot
        if let forced = Self.forcedState {
            snapshot = TryNextSnapshot(state: forced, pairs: [])
        } else if songs.count < 2 {
            snapshot = TryNextSnapshot(state: .noLibrary, pairs: [])
        } else {
            let picks = await Self.picks(songs: songs, graph: library.graph, context: library.mixContext)
            let pairs = picks.compactMap(Self.pair)
            // No pairs is "all tried" only when at least two songs have a key and a BPM to compare; before
            // that the library is still being read (the previews), and the widget says so.
            let empty: TryNextSnapshot.State = TryNextPicks.shortfall(songs: songs) == .stillReading ? .reading : .allTried
            snapshot = TryNextSnapshot(state: pairs.isEmpty ? empty : .pairs, pairs: Self.keepingToday(pairs))
        }
        guard let folder = TryNextStore.folder, let url = TryNextStore.snapshotURL else { return }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let pairs = snapshot.pairs
            for song in pairs.flatMap({ [$0.from, $0.into] }) {
                guard let name = song.art, !FileManager.default.fileExists(atPath: folder.appending(path: name).path) else { continue }
                await Self.saveArt(of: library.song(song.id), as: folder.appending(path: name))
            }
            // Art that didn't arrive stays the key-colour tile.
            var written = snapshot
            for index in written.pairs.indices {
                written.pairs[index].from.art = Self.existing(written.pairs[index].from.art, in: folder)
                written.pairs[index].into.art = Self.existing(written.pairs[index].into.art, in: folder)
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(written)
            if (try? Data(contentsOf: url)) != data {
                try data.write(to: url, options: .atomic)
                WidgetCenter.shared.reloadTimelines(ofKind: TryNextStore.kind)
            }
            Self.removeArt(in: folder, keeping: Set(written.pairs.flatMap { [$0.from.art, $0.into.art] }.compactMap { $0 }))
        } catch {
            Self.log.error("Couldn't write Try Next: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static var forcedState: TryNextSnapshot.State? {
        #if DEBUG
        switch DebugFlags.string("StarhopTryNext")?.lowercased() {
        case "nolibrary": return .noLibrary
        case "reading": return .reading
        case "alltried": return .allTried
        default: return nil
        }
        #else
        return nil
        #endif
    }

    @concurrent
    private nonisolated static func picks(songs: [Song], graph: TransitionGraph, context: MixCheck.Context) async -> [TryNextPicks.Pick] {
        TryNextPicks.picks(songs: songs, graph: graph, context: context)
    }

    private static func pair(_ pick: TryNextPicks.Pick) -> TryNextSnapshot.Pair? {
        let band: TryNextSnapshot.Band
        switch pick.result.band {
        case .shouldWork: band = .shouldWork
        case .needsTrick: band = .needsTrick
        case .worthATry: band = .worthATry
        default: return nil
        }
        guard let word = MixCheckText.bandWord(pick.result) else { return nil }
        let clauses = MixCheckText.reasonClauses(pick.result, from: pick.from, to: pick.into).all
        let reason = clauses.joined(separator: ", ")
        return TryNextSnapshot.Pair(
            from: song(pick.from), into: song(pick.into), band: band,
            bandWord: String(localized: word), reason: reason.prefix(1).uppercased() + reason.dropFirst(),
            reasonClauses: clauses
        )
    }

    private static func song(_ song: Song) -> TryNextSnapshot.Song {
        let key = song.effectiveKey
        let color = key.map { KeyPalette.color($0, scheme: KeyPalette.Scheme.dark) }
        return TryNextSnapshot.Song(
            id: song.id,
            title: song.display.title,
            artist: song.display.artists,
            key: key.map(KeyName.code),
            keyColor: color.map { TryNextSnapshot.RGB(red: $0.red, green: $0.green, blue: $0.blue) },
            bpm: song.effectiveBPM.map(BPMText.whole),
            art: artName(song.artworkURL)
        )
    }

    /// Today's pair stays where today's day finds it, when it's still among the new pairs.
    private static func keepingToday(_ pairs: [TryNextSnapshot.Pair]) -> [TryNextSnapshot.Pair] {
        let now = Date()
        guard !pairs.isEmpty, let shown = TryNextStore.read()?.pair(on: now),
              let at = pairs.firstIndex(where: { $0.from.id == shown.from.id && $0.into.id == shown.into.id }) else { return pairs }
        let count = pairs.count
        let shift = ((at - TryNextSnapshot.index(on: now, count: count)) % count + count) % count
        return Array(pairs[shift...] + pairs[..<shift])
    }

    // MARK: - Art

    /// The art's file: named for its address, so a song's art is fetched once and a new cover is a new file.
    private static func artName(_ template: String?) -> String? {
        guard let template, !template.isEmpty else { return nil }
        let digest = SHA256.hash(data: Data(template.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        return "art-\(digest).jpg"
    }

    private static func existing(_ name: String?, in folder: URL) -> String? {
        guard let name, FileManager.default.fileExists(atPath: folder.appending(path: name).path) else { return nil }
        return name
    }

    private static func saveArt(of song: Song?, as url: URL) async {
        guard let song, let source = ArtworkLoader.url(template: song.artworkURL, points: 120, scale: 2),
              let image = await ArtworkLoader.shared.image(for: source) else { return }
        let side = artPixels
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return }
        context.interpolationQuality = .high
        // Square art fills the square; anything else is cropped to its middle, as `ArtworkView` fills.
        let scale = CGFloat(side) / CGFloat(min(image.width, image.height))
        let width = CGFloat(image.width) * scale, height = CGFloat(image.height) * scale
        context.draw(image, in: CGRect(x: (CGFloat(side) - width) / 2, y: (CGFloat(side) - height) / 2, width: width, height: height))
        guard let thumbnail = context.makeImage() else { return }
        // Written under a temporary name and renamed, so the widget, which reads while the app writes, never
        // meets half a picture: a file that's there is whole. A failed write leaves no file, and the song's
        // tile stays the key-colour one.
        do {
            try AtomicFileWrite.replace(url) { temporary in
                guard let destination = CGImageDestinationCreateWithURL(temporary as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                CGImageDestinationAddImage(destination, thumbnail, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
                guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
            }
        } catch {
            Self.log.error("Couldn't write a song's art for Try Next: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func removeArt(in folder: URL, keeping names: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        // Art no pair uses, and what an interrupted write left under its temporary name.
        for name in files where (name.hasPrefix("art-") && !names.contains(name)) || AtomicFileWrite.isTemporary(name) {
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }
}
