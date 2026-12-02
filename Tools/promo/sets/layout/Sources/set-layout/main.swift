// Usage: set-layout <crate json> <out json>
// The same call the Star Map makes for Linked Songs (NetworkLayout.compute, show .linked, no pins), so these are the
// positions the app would chart for this crate, in layout points centred near the origin, y down as the app draws.
import Foundation
import StarhopCore

struct Crate: Decodable {
    struct Track: Decodable { let id: String }
    struct Link: Decodable { let from: String; let to: String; let kind: String? }
    let tracks: [Track]
    let links: [Link]
}
let args = CommandLine.arguments
guard args.count == 3 else { fatalError("usage: set-layout <crate json> <out json>") }
let crate = try JSONDecoder().decode(Crate.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let transitions = crate.links.filter { ($0.kind ?? "transition") == "transition" }
    .map { Transition(from: $0.from, to: $0.to, kind: .transition, status: .played) }
// Turned for a portrait picture, as the Star Map turns its chart for an iPhone held upright (the posts are 4:5).
let layout = NetworkLayout.compute(songIDs: crate.tracks.map(\.id), transitions: transitions, show: .linked)
    .oriented(width: 4, height: 5)
var out: [String: [Double]] = [:]
for star in layout.stars { out[star.id] = [star.position.x, star.position.y] }
let data = try JSONSerialization.data(withJSONObject: ["positions": out, "medianLine": layout.medianLineLength], options: [.sortedKeys])
try data.write(to: URL(fileURLWithPath: args[2]))
print("\(layout.stars.count) stars, \(layout.lines.count) lines, median line \(Int(layout.medianLineLength)) pt")
