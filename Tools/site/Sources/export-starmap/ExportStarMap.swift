// From the repo root: CLANG_MODULE_CACHE_PATH="$PWD/build/cache/clang" swift run --disable-sandbox --package-path Tools/site --scratch-path "$PWD/build/swiftpm" --cache-path "$PWD/build/swiftpm-cache" --config-path "$PWD/build/swiftpm-config" --security-path "$PWD/build/swiftpm-security" export-starmap
// If the demo backup is missing, generate it with python3 Tools/storeshots/demo/make_demo.py.
import Foundation
import StarhopCore

@main
struct ExportStarMap {
    struct Point: Encodable {
        let x: Double
        let y: Double
    }

    struct Star: Encodable {
        let id: String
        let title: String
        let key: String
        let color: String
        let position: Point
    }

    struct Curve: Encodable {
        let start: Point
        let control: Point
        let end: Point
    }

    struct Link: Encodable {
        let from: String
        let to: String
        let curve: Curve?
    }

    struct Chart: Encodable {
        let aspect: Double
        let stars: [Star]
        let links: [Link]
    }

    enum ExportError: Error {
        case expectedDemoLibrary, missingKey(String), invalidBounds
    }

    static func main() throws {
        let input = URL(filePath: "Tools/storeshots/demo/Starhop Demo.segue.json")
        let library = try BackupFile.read(Data(contentsOf: input)).snapshot()
        guard !library.songs.isEmpty, library.songs.allSatisfy({ $0.id.hasPrefix("demo:") }) else {
            throw ExportError.expectedDemoLibrary
        }
        let songs = Dictionary(uniqueKeysWithValues: library.songs.map { ($0.id, $0) })
        let keys = try songs.mapValues { song in
            guard let key = song.effectiveKey else { throw ExportError.missingKey(song.id) }
            return Camelot.toCamelot(key)
        }
        let keyDates = songs.mapValues { ($0.key?.date ?? $0.addedAt).timeIntervalSinceReferenceDate }

        // SkyBanner's wide Links view uses the unpinned Constellations layout with All Songs.
        let layout = NetworkLayout.compute(
            songIDs: songs.keys, transitions: library.transitions, show: .all, keys: keys, keyedAt: keyDates
        )
        let bounds = layout.bounds
        guard bounds.width > 0, bounds.height > 0 else { throw ExportError.invalidBounds }

        func normalize(_ p: MapPoint) -> Point {
            Point(x: roundCoordinate((p.x - bounds.minX) / bounds.width),
                  y: roundCoordinate((p.y - bounds.minY) / bounds.height))
        }

        let stars = layout.stars.map { star in
            let key = keys[star.id]!
            return Star(id: star.id, title: songs[star.id]!.title, key: key.code,
                        color: hex(KeyPalette.color(key, scheme: .dark)), position: normalize(star.position))
        }
        let links = layout.lines.map { line in
            let curve = layout.curve(line, zoom: 1).map {
                Curve(start: normalize($0.start), control: normalize($0.control), end: normalize($0.end))
            }
            return Link(from: layout.stars[line.from].id, to: layout.stars[line.to].id, curve: curve)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let chart = Chart(aspect: roundCoordinate(bounds.width / bounds.height), stars: stars, links: links)
        let data = try encoder.encode(chart) + Data([0x0A])
        try data.write(to: URL(filePath: "site/starmap.json"), options: .atomic)
        print("Exported \(stars.count) stars and \(links.count) links to site/starmap.json")
    }

    static func roundCoordinate(_ value: Double) -> Double {
        (value * 1_000_000).rounded() / 1_000_000
    }

    static func hex(_ color: SRGBColor) -> String {
        let channels = [color.red, color.green, color.blue].map { Int(($0 * 255).rounded()) }
        return String(format: "#%02x%02x%02x", channels[0], channels[1], channels[2])
    }
}
