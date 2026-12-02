import Foundation
import zlib

/// A set or a path as a share link carries it (docs/design/share-links.md, The link): its name, its songs in
/// order with what another library needs to find them (title, artist, Camelot key, BPM, Apple Music ID) and
/// where each star sat on the sender's card, and its links with their technique. Never notes, ratings, play
/// counts, dates, file names or anything about the sender: a link carries the shape of the mix, not an
/// opinion of it.
public struct SharedSelection: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        /// A set.
        case set
        /// Find a Path's route, or a chain (with its own name).
        case path
    }

    public struct Song: Sendable, Hashable {
        public var title: String
        public var artist: String
        public var key: CamelotKey?
        public var bpm: Double?
        /// The Apple Music catalog ID, when the song has one.
        public var appleMusicID: String?
        /// Where the star sat on the sender's card: 0 to 1 across and down the band its stars were framed into
        /// (`CardCamera.linkPlace`). Nil when the link came without one (`SharedSelection.places`).
        public var place: MapPoint?

        public init(
            title: String, artist: String, key: CamelotKey? = nil, bpm: Double? = nil, appleMusicID: String? = nil,
            place: MapPoint? = nil
        ) {
            self.title = title
            self.artist = artist
            self.key = key
            self.bpm = bpm
            self.appleMusicID = appleMusicID
            self.place = place
        }

        /// The song's key as the library keeps it.
        public var musicalKey: MusicalKey? {
            key.map(Camelot.fromCamelot)
        }
    }

    /// A transition between two of the songs, by their places in `songs`.
    public struct Link: Sendable, Hashable {
        public var from: Int
        public var to: Int
        public var technique: Technique?

        public init(from: Int, to: Int, technique: Technique? = nil) {
            self.from = from
            self.to = to
            self.technique = technique
        }
    }

    public var kind: Kind
    /// A set's or chain's own name; a path's route name ("Velvet Static to Tidewater").
    public var name: String
    /// In order, at most `SharedLink.songLimit`.
    public var songs: [Song]
    public var links: [Link]
    /// How many songs past the first `SharedLink.songLimit` the link left out.
    public var more: Int
    /// The height over the width of the band the sender's card framed its stars into (`r`), so a reader frames the
    /// places at their true proportions. Nil when the link didn't say: read it as `defaultAspect`.
    public var aspect: Double?

    /// The aspect a reader assumes when a link gives none, as the shared page does.
    public static let defaultAspect = 0.5625

    public init(kind: Kind, name: String, songs: [Song], links: [Link] = [], more: Int = 0, aspect: Double? = nil) {
        self.kind = kind
        self.name = name
        self.songs = songs
        self.links = links
        self.more = max(more, 0)
        self.aspect = aspect
    }

    /// The places' band, height over width: the link's, else `defaultAspect`.
    public var bandAspect: Double {
        aspect ?? Self.defaultAspect
    }

    /// A selection of `songs` in order, linked one to the next (a set's running order, a path's hops), each
    /// link with the technique `technique` gives it. Past `SharedLink.songLimit` songs it keeps the first
    /// ones and counts the rest in `more`. A song straight after itself isn't linked to itself.
    public static func running(
        kind: Kind, name: String, songs: [Song], technique: (Int, Int) -> Technique? = { _, _ in nil }
    ) -> SharedSelection {
        let kept = Array(songs.prefix(SharedLink.songLimit))
        var links: [Link] = []
        for index in kept.indices.dropFirst() where !kept[index - 1].isSameSong(as: kept[index]) {
            links.append(Link(from: index - 1, to: index, technique: technique(index - 1, index)))
        }
        return SharedSelection(kind: kind, name: name, songs: kept, links: links, more: songs.count - kept.count)
    }

    /// Every song's place: the sender's, or for a link without them all (a set sheet sent before its card was
    /// drawn), the Star Map's own layout of these songs and their links (`NetworkLayout`), framed into a band
    /// the card's width and `bandAspect` its height, with the card's 30 pt sides and 24 pt top and bottom.
    public var places: [MapPoint] {
        let given = songs.compactMap(\.place)
        if given.count == songs.count { return given }
        return Self.layoutPlaces(count: songs.count, links: links, aspect: bandAspect)
    }

    /// This selection with every song's place filled in (`places`) and the band's aspect said, so the link
    /// always carries both.
    public func placed() -> SharedSelection {
        var copy = self
        let places = places
        for index in copy.songs.indices { copy.songs[index].place = places[index] }
        copy.aspect = bandAspect
        return copy
    }

    /// `places` for songs that came with none.
    public static func layoutPlaces(count: Int, links: [Link], aspect: Double = defaultAspect) -> [MapPoint] {
        guard count > 1 else { return Array(repeating: MapPoint(x: 0.5, y: 0.5), count: count) }
        let ids = (0..<count).map { String(format: "s%03d", $0) }
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let transitions = links.map { Transition(from: ids[$0.from], to: ids[$0.to], createdAt: date) }
        let layout = NetworkLayout.compute(songIDs: ids, transitions: transitions, show: .all)
        let points = ids.map { layout.star($0)?.position ?? MapPoint(x: 0, y: 0) }
        // A band the card's width, 360 pt, `aspect` as tall, the stars kept 30 pt from the sides and 24 pt from
        // the top and bottom, the shape's own proportions kept.
        let band = (width: 360.0, height: 360.0 * min(max(aspect, 0.2), 2))
        let room = (width: band.width - 60, height: band.height - 48)
        let xs = points.map(\.x), ys = points.map(\.y)
        let minX = xs.min() ?? 0, maxX = xs.max() ?? 0, minY = ys.min() ?? 0, maxY = ys.max() ?? 0
        let spanX = maxX - minX, spanY = maxY - minY
        let scale = min(spanX > 0 ? room.width / spanX : .infinity, spanY > 0 ? room.height / spanY : .infinity)
        let fit = scale.isFinite ? scale : 1
        return points.map { point in
            let x = band.width / 2 + (point.x - (minX + maxX) / 2) * fit
            let y = band.height / 2 + (point.y - (minY + maxY) / 2) * fit
            return MapPoint(x: x / band.width, y: y / band.height)
        }
    }
}

extension SharedSelection.Song {
    /// The same song by its Apple Music ID, else by its title and artist as typed.
    func isSameSong(as other: Self) -> Bool {
        if let id = appleMusicID, let otherID = other.appleMusicID { return id == otherID }
        return title == other.title && artist == other.artist
    }
}

extension Song {
    /// The fields of this song that may travel in a share link (docs/design/share-links.md): its title and
    /// artist, its key as a Camelot code and its BPM as the library has them, and its Apple Music catalog ID.
    public func shared(place: MapPoint? = nil) -> SharedSelection.Song {
        let fromID = SongID.scheme(of: id) == .appleMusic ? SongID.value(of: id) : nil
        let catalogID = [appleMusicId, fromID].compactMap { $0 }.first(where: SongID.isCatalogID)
        return SharedSelection.Song(
            title: title, artist: artist, key: effectiveKey.map(Camelot.toCamelot),
            bpm: effectiveBPM.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }, appleMusicID: catalogID, place: place
        )
    }
}

/// The share link (docs/design/share-links.md, The link): `https://christoforakis.com/starhop/s#v1.<payload>`.
///
/// The payload is the selection as compact JSON, compressed as raw DEFLATE (RFC 1951, no zlib header or
/// checksum: Foundation's `.zlib`, which a browser reads with `DecompressionStream("deflate-raw")`), then
/// base64url with no padding. It rides after the `#`, so it never reaches a server. `v1.` versions it: a
/// reader that meets a later version says the link is from a newer Starhop.
///
/// The JSON, every key short:
///
///     {"k":"set","n":"Friday at Kiln","r":0.464,
///      "s":[{"t":"Lemonade Lido","a":"Pablo Serrat","k":"7B","b":115,"am":"1599999999","p":[0.18,0.12]}],
///      "l":[[0,1,"blend"],[1,2,null]],"m":3}
///
/// `k` is "set" or "path" (a chain goes as a path, under its own name). `r`, which the spec added after its
/// first draft (the lead, 2026-12-01), is the card's map band height over its width, to three decimals, so a
/// reader frames `p` at its true proportions; a reader without it assumes 0.5625. An unknown key or BPM is
/// left out, and so is `am` without an ID and `m` with nothing more.
public enum SharedLink {
    public static let host = "christoforakis.com"
    public static let path = "/starhop/s"
    /// The most songs a link carries; past it, `m` counts the rest.
    public static let songLimit = 100
    /// The version this build writes and reads.
    public static let version = 1
    /// The longest name, title or artist a link carries, in characters and in bytes of UTF-8 (a character of
    /// stacked combining marks can run to thousands); longer ones are cut at a character's end.
    static let textLimit = 200
    static let textByteLimit = 1024
    /// Bounds on what a reader takes in, since anyone can write a fragment: the fragment and the JSON it
    /// inflates to, the songs a link may count past its own (`m`), and its distinct links. Past the last two
    /// the link is broken.
    static let fragmentLimit = 64 * 1024
    static let jsonLimit = 512 * 1024
    static let moreLimit = 10_000
    static let linkLimit = 300

    /// What a share link holds.
    public enum Reading: Sendable, Hashable {
        case selection(SharedSelection)
        /// A later version than this build reads (`v2.` and up).
        case newer
        /// It doesn't decode: cut short, mangled, or not a payload at all.
        case broken
    }

    /// The link for `selection`.
    public static func url(for selection: SharedSelection) -> URL {
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = host
        parts.path = path
        parts.fragment = fragment(for: selection)
        // A scheme, a plain host and path and a base64url fragment always make a URL.
        return parts.url ?? URL(string: "https://\(host)\(path)")!
    }

    /// True when `url` is a share link's address, whatever its fragment holds: `/starhop/s` on
    /// christoforakis.com (or www.), over https or http, with or without a trailing slash.
    public static func isShareLink(_ url: URL) -> Bool {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = parts.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let urlHost = parts.host?.lowercased(), urlHost == host || urlHost == "www." + host else { return false }
        let trimmed = parts.path.hasSuffix("/") ? String(parts.path.dropLast()) : parts.path
        return trimmed.lowercased() == path
    }

    /// What a share link holds; nil for a URL that isn't one.
    public static func read(_ url: URL) -> Reading? {
        guard isShareLink(url) else { return nil }
        let fragment = URLComponents(url: url, resolvingAgainstBaseURL: false)?.fragment ?? ""
        return decode(fragment: fragment)
    }

    // MARK: - Writing

    /// `v1.` and the payload.
    public static func fragment(for selection: SharedSelection) -> String {
        "v\(version)." + base64URL(deflate(json(for: selection)))
    }

    /// The selection as the link's JSON, compact, its names and titles cut to `textLimit` characters.
    public static func json(for selection: SharedSelection) -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        return (try? encoder.encode(Payload(selection))) ?? Data("{}".utf8)
    }

    /// Raw DEFLATE (no zlib header): Foundation's `.zlib` is Apple's COMPRESSION_ZLIB, which writes RFC 1951.
    static func deflate(_ data: Data) -> Data {
        ((try? (data as NSData).compressed(using: .zlib)) as Data?) ?? Data()
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    // MARK: - Reading

    /// What a fragment holds: `v1.` and a payload that decodes, a later version, or broken.
    public static func decode(fragment: String) -> Reading {
        guard fragment.utf8.count <= fragmentLimit, fragment.first == "v", let dot = fragment.firstIndex(of: ".") else {
            return .broken
        }
        let number = fragment[fragment.index(after: fragment.startIndex)..<dot]
        guard !number.isEmpty, number.allSatisfy(\.isASCII), let version = Int(number) else { return .broken }
        guard version <= Self.version else { return .newer }
        guard version == Self.version,
              let compressed = data(base64URL: String(fragment[fragment.index(after: dot)...])),
              let json = inflate(compressed),
              let payload = try? JSONDecoder().decode(Payload.self, from: json)
        else { return .broken }
        return .selection(payload.selection)
    }

    static func data(base64URL text: String) -> Data? {
        guard !text.isEmpty, text.utf8.count % 4 != 1, text.utf8.allSatisfy({
            switch $0 {
            case UInt8(ascii: "-"), UInt8(ascii: "_"), UInt8(ascii: "0")...UInt8(ascii: "9"),
                 UInt8(ascii: "A")...UInt8(ascii: "Z"), UInt8(ascii: "a")...UInt8(ascii: "z"): true
            default: false
            }
        }) else { return nil }
        let padded = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            + String(repeating: "=", count: (4 - text.utf8.count % 4) % 4)
        return Data(base64Encoded: padded)
    }

    /// Inflates raw DEFLATE, at most `jsonLimit` bytes out, and only a stream that ends where the data does.
    static func inflate(_ data: Data) -> Data? {
        guard !data.isEmpty else { return nil }
        return data.withUnsafeBytes { input -> Data? in
            guard let source = input.bindMemory(to: UInt8.self).baseAddress else { return nil }
            var output = Data(count: jsonLimit + 1)
            let count = output.withUnsafeMutableBytes { buffer -> Int? in
                guard let destination = buffer.bindMemory(to: UInt8.self).baseAddress else { return nil }
                var stream = z_stream()
                guard inflateInit2_(&stream, -MAX_WBITS, ZLIB_VERSION, Int32(MemoryLayout<z_stream>.size)) == Z_OK else {
                    return nil
                }
                defer { inflateEnd(&stream) }
                stream.next_in = UnsafeMutablePointer(mutating: source)
                stream.avail_in = UInt32(input.count)
                stream.next_out = destination
                stream.avail_out = UInt32(buffer.count)
                guard zlib.inflate(&stream, Z_FINISH) == Z_STREAM_END, stream.avail_in == 0, stream.avail_out > 0 else {
                    return nil
                }
                return Int(stream.total_out)
            }
            guard let count else { return nil }
            output.count = count
            return output
        }
    }
}

// MARK: - The JSON

/// The link's JSON (`SharedLink`). Reading is strict about its shape (a kind, a name, one to 100 songs each
/// with a title, at most 300 distinct links, at most 10,000 songs counted past them) and lenient about a value
/// it can do without: a key, BPM, ID or place it can't read is left out, and so is a link between songs it
/// doesn't have, a song linked to itself, a link given twice (the first stands) or a technique this build
/// doesn't know.
private struct Payload: Codable {
    var selection: SharedSelection

    init(_ selection: SharedSelection) {
        self.selection = selection
    }

    private enum Keys: String, CodingKey {
        case kind = "k", name = "n", aspect = "r", songs = "s", links = "l", more = "m"
    }

    private enum SongKeys: String, CodingKey {
        case title = "t", artist = "a", key = "k", bpm = "b", appleMusicID = "am", place = "p"
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(selection.kind.rawValue, forKey: .kind)
        try c.encode(Self.cut(selection.name), forKey: .name)
        if let aspect = selection.aspect, aspect.isFinite, aspect > 0 {
            try c.encode(Self.rounded(aspect, places: 3), forKey: .aspect)
        }
        var songs = c.nestedUnkeyedContainer(forKey: .songs)
        for song in selection.songs.prefix(SharedLink.songLimit) {
            var s = songs.nestedContainer(keyedBy: SongKeys.self)
            try s.encode(Self.cut(song.title), forKey: .title)
            try s.encode(Self.cut(song.artist), forKey: .artist)
            try s.encodeIfPresent(song.key?.code, forKey: .key)
            if let bpm = song.bpm, bpm.isFinite, bpm > 0 {
                try s.encode(Self.rounded(bpm, places: 2), forKey: .bpm)
            }
            if let id = song.appleMusicID, SongID.isCatalogID(id) {
                try s.encode(id, forKey: .appleMusicID)
            }
            if let place = song.place, place.x.isFinite, place.y.isFinite {
                try s.encode([Self.unit(place.x), Self.unit(place.y)], forKey: .place)
            }
        }
        // Only what a reader takes in (`init(from:)`), so a link this build writes always reads back.
        var links = c.nestedUnkeyedContainer(forKey: .links)
        let count = min(selection.songs.count, SharedLink.songLimit)
        var written: Set<Int> = []
        for link in selection.links where Self.isValid(link, count: count) {
            guard written.count < SharedLink.linkLimit else { break }
            guard written.insert(Self.pair(link, count: count)).inserted else { continue }
            var l = links.nestedUnkeyedContainer()
            try l.encode(link.from)
            try l.encode(link.to)
            if let technique = link.technique { try l.encode(technique.rawValue) } else { try l.encodeNil() }
        }
        let past = max(selection.songs.count - SharedLink.songLimit, 0)
        let more = min(min(selection.more, SharedLink.moreLimit) + past, SharedLink.moreLimit)
        if more > 0 { try c.encode(more, forKey: .more) }
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        guard let kind = SharedSelection.Kind(rawValue: try c.decode(String.self, forKey: .kind)) else {
            throw DecodingError.dataCorruptedError(forKey: .kind, in: c, debugDescription: "An unknown kind.")
        }
        let name = Self.cut(try c.decode(String.self, forKey: .name))
        var songsContainer = try c.nestedUnkeyedContainer(forKey: .songs)
        var songs: [SharedSelection.Song] = []
        while !songsContainer.isAtEnd {
            guard songs.count < SharedLink.songLimit else {
                throw DecodingError.dataCorruptedError(in: songsContainer, debugDescription: "More than 100 songs.")
            }
            let s = try songsContainer.nestedContainer(keyedBy: SongKeys.self)
            let title = Self.cut(try s.decode(String.self, forKey: .title))
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw DecodingError.dataCorruptedError(forKey: .title, in: s, debugDescription: "A song with no title.")
            }
            let artist = Self.cut((try? s.decodeIfPresent(String.self, forKey: .artist)) ?? "")
            let key = (try? s.decodeIfPresent(String.self, forKey: .key)).flatMap(Self.camelot)
            let bpm = (try? s.decodeIfPresent(Double.self, forKey: .bpm)).flatMap { $0.isFinite && $0 > 0 && $0 < 1000 ? $0 : nil }
            let id = (try? s.decodeIfPresent(String.self, forKey: .appleMusicID)).flatMap { SongID.isCatalogID($0) ? $0 : nil }
            let place = (try? s.decodeIfPresent([Double].self, forKey: .place)).flatMap { values -> MapPoint? in
                guard values.count == 2, values.allSatisfy(\.isFinite) else { return nil }
                return MapPoint(x: min(max(values[0], 0), 1), y: min(max(values[1], 0), 1))
            }
            songs.append(SharedSelection.Song(title: title, artist: artist, key: key, bpm: bpm, appleMusicID: id, place: place))
        }
        guard !songs.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .songs, in: c, debugDescription: "No songs.")
        }
        // A ~1 KB fragment can inflate to tens of thousands of links, each a transition the shared sheet's sky
        // places and walks: one per pair, and past 300 of them the link is broken.
        var links: [SharedSelection.Link] = []
        var pairs: Set<Int> = []
        if c.contains(.links), !(try c.decodeNil(forKey: .links)), var linksContainer = try? c.nestedUnkeyedContainer(forKey: .links) {
            while !linksContainer.isAtEnd {
                guard var l = try? linksContainer.nestedUnkeyedContainer() else {
                    _ = try? linksContainer.decode(AnyValue.self)
                    continue
                }
                guard let from = try? l.decode(Int.self), let to = try? l.decode(Int.self) else { continue }
                let technique = l.isAtEnd ? nil : (try? l.decodeIfPresent(String.self)).flatMap(Technique.init(rawValue:))
                let link = SharedSelection.Link(from: from, to: to, technique: technique)
                guard Self.isValid(link, count: songs.count), pairs.insert(Self.pair(link, count: songs.count)).inserted else {
                    continue
                }
                guard links.count < SharedLink.linkLimit else {
                    throw DecodingError.dataCorruptedError(in: linksContainer, debugDescription: "More than 300 links.")
                }
                links.append(link)
            }
        }
        // `m` sizes nothing, but past 10,000 it's no set anyone sent: broken. A count it can't read (negative,
        // fractional, not a number) is none.
        let more = (try? c.decodeIfPresent(Double.self, forKey: .more)) ?? 0
        guard more <= Double(SharedLink.moreLimit) else {
            throw DecodingError.dataCorruptedError(forKey: .more, in: c, debugDescription: "More than 10,000 songs left out.")
        }
        let moreCount = more >= 0 && more == more.rounded() ? Int(more) : 0
        let aspect = (try? c.decodeIfPresent(Double.self, forKey: .aspect)).flatMap { $0.isFinite && $0 > 0.05 && $0 < 20 ? $0 : nil }
        selection = SharedSelection(kind: kind, name: name, songs: songs, links: links, more: moreCount, aspect: aspect)
    }

    /// Something in a list that isn't a link, read past.
    private struct AnyValue: Decodable {
        init(from decoder: any Decoder) throws {}
    }

    private static func isValid(_ link: SharedSelection.Link, count: Int) -> Bool {
        (0..<count).contains(link.from) && (0..<count).contains(link.to) && link.from != link.to
    }

    /// A link's one number for the pair `link` joins, one way: from and to below `count`.
    private static func pair(_ link: SharedSelection.Link, count: Int) -> Int {
        link.from * count + link.to
    }

    /// `text` cut to `textLimit` characters and `textByteLimit` bytes of UTF-8, at a character's end. A single
    /// character longer than the byte limit (a pile of combining marks) leaves nothing.
    private static func cut(_ text: String) -> String {
        var end = text.startIndex
        var characters = 0
        var bytes = 0
        while end < text.endIndex, characters < SharedLink.textLimit {
            let next = text.index(after: end)
            bytes += text[end..<next].utf8.count
            guard bytes <= SharedLink.textByteLimit else { break }
            characters += 1
            end = next
        }
        return end == text.endIndex ? text : String(text[..<end])
    }

    /// "7B": a number from 1 to 12 and A or B.
    private static func camelot(_ code: String) -> CamelotKey? {
        let trimmed = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard let letter = trimmed.last.flatMap({ CamelotKey.Letter(rawValue: String($0)) }),
              let number = Int(trimmed.dropLast()), CamelotKey.numberRange.contains(number) else { return nil }
        return CamelotKey(number: number, letter: letter)
    }

    /// A place, 0 to 1, to three decimals: a third of a point on the card.
    private static func unit(_ value: Double) -> Double {
        rounded(min(max(value, 0), 1), places: 3)
    }

    private static func rounded(_ value: Double, places: Int) -> Double {
        let factor = pow(10, Double(places))
        return (value * factor).rounded() / factor
    }
}
