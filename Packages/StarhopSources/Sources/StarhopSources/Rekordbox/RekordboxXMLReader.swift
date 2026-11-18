import Foundation
import StarhopCore

/// Why a rekordbox XML file didn't read.
public enum RekordboxXMLError: Error, Sendable, Hashable {
    /// Not XML at all, or broken XML.
    case malformed
    /// XML, but not a rekordbox collection (no `DJ_PLAYLISTS` with a `COLLECTION`).
    case notRekordbox
}

/// Reads a rekordbox collection exported as XML (docs/spec/sources.md, "rekordbox collection XML"):
///
/// ```xml
/// <DJ_PLAYLISTS Version="1.0.0">
///   <COLLECTION Entries="1">
///     <TRACK TrackID="1" Name="Ritual" Artist="Tiësto" AverageBpm="125.00" Tonality="Am" TotalTime="198" ...>
///       <TEMPO .../>
///       <POSITION_MARK Name="" Type="0" Start="32.1" Num="-1"/>
///     </TRACK>
///   </COLLECTION>
///   <PLAYLISTS>
///     <NODE Type="0" Name="ROOT">
///       <NODE Name="Friday" Type="1" KeyType="0" Entries="1"><TRACK Key="1"/></NODE>
///     </NODE>
///   </PLAYLISTS>
/// </DJ_PLAYLISTS>
/// ```
///
/// A track with no `TrackID` or no `Name` is skipped; the rest of the file still reads. Attribute names are
/// matched without regard to case, since other tools that write this format don't all agree.
public struct RekordboxXMLReader: Sendable {
    public init() {}

    public func read(_ data: Data) throws(RekordboxXMLError) -> RekordboxCollection {
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        let parsed = parser.parse()
        guard delegate.sawRoot, delegate.sawCollection else {
            throw parsed ? .notRekordbox : (delegate.sawRoot ? .malformed : .notRekordbox)
        }
        guard parsed || !delegate.tracks.isEmpty else { throw .malformed }
        return delegate.collection()
    }

    /// Builds the collection as the parser walks the file.
    private final class Delegate: NSObject, XMLParserDelegate {
        var sawRoot = false
        var sawCollection = false
        var tracks: [RekordboxTrack] = []
        var skipped = 0
        var playlists: [RekordboxPlaylist] = []

        private var inCollection = false
        private var inPlaylists = false
        private var current: RekordboxTrack?
        /// The NODE stack inside PLAYLISTS: each folder's name, or a playlist being read.
        private var nodes: [Node] = []

        private struct Node {
            var name: String
            var isPlaylist: Bool
            var keyedByLocation: Bool
            var entries: [String] = []
        }

        func collection() -> RekordboxCollection {
            let byLocation = Dictionary(
                tracks.compactMap { track in track.location.map { ($0, track.trackID) } },
                uniquingKeysWith: { first, _ in first }
            )
            let resolved = playlists.map { playlist in
                var playlist = playlist
                playlist.trackIDs = playlist.trackIDs.compactMap { entry in
                    entry.hasPrefix(Self.locationPrefix) ? byLocation[String(entry.dropFirst(Self.locationPrefix.count))] : entry
                }
                return playlist
            }
            return RekordboxCollection(tracks: tracks, playlists: resolved, skippedTracks: skipped)
        }

        private static let locationPrefix = "\u{1}location:"

        func parser(
            _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
            qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]
        ) {
            let attributes = Attributes(attributeDict)
            switch elementName.uppercased() {
            case "DJ_PLAYLISTS":
                sawRoot = true
            case "COLLECTION":
                sawCollection = true
                inCollection = true
            case "PLAYLISTS":
                inPlaylists = true
            case "TRACK" where inCollection:
                current = Self.track(attributes)
                if current == nil { skipped += 1 }
            case "POSITION_MARK" where current != nil:
                if let cue = Self.cue(attributes) { current?.cues.append(cue) }
            case "NODE" where inPlaylists:
                let isPlaylist = attributes["Type"] == "1"
                nodes.append(Node(
                    name: attributes["Name"] ?? "", isPlaylist: isPlaylist, keyedByLocation: attributes["KeyType"] == "1"
                ))
            case "TRACK" where inPlaylists:
                guard let node = nodes.last, node.isPlaylist, let key = attributes["Key"], !key.isEmpty else { return }
                nodes[nodes.count - 1].entries.append(node.keyedByLocation ? Self.locationPrefix + key : key)
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            switch elementName.uppercased() {
            case "COLLECTION":
                inCollection = false
            case "PLAYLISTS":
                inPlaylists = false
                nodes.removeAll()
            case "TRACK" where inCollection:
                if let current { tracks.append(current) }
                current = nil
            case "NODE" where inPlaylists:
                guard let node = nodes.popLast() else { return }
                if node.isPlaylist {
                    // Without the root folder ("ROOT"), which every export has.
                    let folders = nodes.dropFirst().map(\.name)
                    playlists.append(RekordboxPlaylist(name: node.name, folders: Array(folders), trackIDs: node.entries))
                }
            default:
                break
            }
        }

        // MARK: Values

        private static func track(_ a: Attributes) -> RekordboxTrack? {
            guard let id = a["TrackID"]?.trimmingCharacters(in: .whitespaces), !id.isEmpty,
                  let name = a["Name"]?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty
            else { return nil }
            let tonality = a["Tonality"]?.trimmingCharacters(in: .whitespaces).nilIfEmpty
            return RekordboxTrack(
                trackID: id,
                title: name,
                artist: a["Artist"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                album: a["Album"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                genre: a["Genre"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                duration: a.number("TotalTime").flatMap { $0 > 0 ? $0 : nil },
                bpm: a.number("AverageBpm").flatMap { $0 > 0 && $0 < 1000 ? $0 : nil },
                tonality: tonality,
                key: tonality.flatMap(Camelot.parseKey),
                isrc: a["ISRC"]?.nilIfEmpty,
                location: a["Location"]?.nilIfEmpty,
                dateAdded: a["DateAdded"]?.nilIfEmpty,
                playCount: a["PlayCount"].flatMap { Int($0) },
                cues: []
            )
        }

        private static func cue(_ a: Attributes) -> RekordboxCue? {
            guard let start = a.number("Start"), start >= 0 else { return nil }
            let kind = a["Type"].flatMap { Int($0) }.flatMap(RekordboxCue.Kind.init(rawValue:)) ?? .cue
            return RekordboxCue(
                name: a["Name"] ?? "", kind: kind, start: start, end: a.number("End"),
                number: a["Num"].flatMap { Int($0) } ?? -1
            )
        }
    }

    /// An element's attributes, looked up without regard to case.
    private struct Attributes {
        private let values: [String: String]

        init(_ raw: [String: String]) {
            values = Dictionary(raw.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { first, _ in first })
        }

        subscript(_ name: String) -> String? {
            values[name.lowercased()]
        }

        /// A number written with a dot, or with a comma by a tool in a comma locale.
        func number(_ name: String) -> Double? {
            guard let text = self[name]?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
            guard let value = Double(text) ?? Double(text.replacingOccurrences(of: ",", with: ".")), value.isFinite else { return nil }
            return value
        }
    }
}

extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
