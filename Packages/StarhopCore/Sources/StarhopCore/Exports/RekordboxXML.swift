import Foundation

/// A set or chain as rekordbox collection XML, which rekordbox's File menu reads ("rekordbox xml" in its
/// preferences, then the tracks and playlists show in its tree).
///
/// The shape follows what rekordbox writes itself (pyrekordbox's documentation of Pioneer's "rekordbox XML
/// Format List", and exports from rekordbox 5.4, 6.6 and 6.8 compared against it):
///
/// ```
/// <?xml version="1.0" encoding="UTF-8"?>
///
/// <DJ_PLAYLISTS Version="1.0.0">
///   <PRODUCT Name="Starhop" Version="1.0" Company="Starhop"/>
///   <COLLECTION Entries="2">
///     <TRACK TrackID="1" Name="Night Drive" Artist="Glass Harbor" Composer="" Album="Coastline" Grouping=""
///            Genre="Dance" Kind="" Size="0" TotalTime="201" DiscNumber="0" TrackNumber="0" Year="2024"
///            AverageBpm="124.20" DateAdded="2026-11-15" BitRate="0" SampleRate="0" Comments="" PlayCount="0"
///            Rating="0" Remixer="" Tonality="Am" Label="" Mix=""/>
///   </COLLECTION>
///   <PLAYLISTS>
///     <NODE Type="0" Name="ROOT" Count="1">
///       <NODE Name="Friday" Type="1" KeyType="0" Entries="2">
///         <TRACK Key="1"/>
///       </NODE>
///     </NODE>
///   </PLAYLISTS>
/// </DJ_PLAYLISTS>
/// ```
/// (Each element is one line in the real output; it's wrapped here to read.)
///
/// - **Collection.** One `TRACK` for each distinct song, numbered from 1 in order of first appearance, with
///   rekordbox's full attribute list in rekordbox's order. What a song doesn't have is written as rekordbox
///   writes an unanalysed track: empty text, `0`, and `AverageBpm="0.00"` and `Tonality=""` for no tempo or
///   key. `AverageBpm` is the song's effective BPM with two decimals. `TotalTime` is whole seconds. `Genre`
///   joins the song's genres with a comma and a space.
/// - **Key.** `Tonality` is rekordbox's classic notation (`tonality(_:)`). It isn't the Camelot code; rekordbox
///   shows and writes its own key names.
/// - **Location.** Only a song the app has a file for (`Options.fileLocations`) gets one, as rekordbox writes
///   it: `file://localhost/` and the absolute path, percent-encoded. Starhop's songs are catalog songs with
///   no file, so by default none has it, and rekordbox lists them without a file behind them.
/// - **Not written.** Beat grids (`TEMPO`) and cues (`POSITION_MARK`): Starhop has neither.
/// - **Playlist.** One playlist under `ROOT` named for the set, listing each slot by `TrackID` (`KeyType` 0),
///   so a song in the set twice is twice in the playlist and once in the collection. A set with no songs is
///   an empty playlist.
/// - **Text.** Attribute values are escaped for XML; characters XML 1.0 can't carry are dropped, and line
///   breaks are written as character references so they survive. Non-ASCII text is written as it is, in UTF-8.
public enum RekordboxXML {
    public struct Options: Sendable, Hashable {
        /// Where a song's own file is on this device, by song ID. File locations are per device and never part
        /// of a song, so the app passes the ones it has.
        public var fileLocations: [String: URL] = [:]
        /// The version the file's `PRODUCT` element names Starhop at. The app passes its own.
        public var productVersion = "1.0"
        /// The zone `DateAdded` is written in, from the day the song joined the library. GMT by default.
        public var timeZone: TimeZone = .gmt

        public init() {}
    }

    /// The XML for `set`, as UTF-8 text.
    public static func document(_ set: ExportedSet, options: Options = Options()) -> String {
        var collection: [Song] = []
        var trackIDs: [String: Int] = [:]
        for song in set.songs where trackIDs[song.id] == nil {
            collection.append(song)
            trackIDs[song.id] = collection.count
        }

        var lines = [
            #"<?xml version="1.0" encoding="UTF-8"?>"#,
            "",
            #"<DJ_PLAYLISTS Version="1.0.0">"#,
            "  " + element("PRODUCT", [("Name", "Starhop"), ("Version", options.productVersion), ("Company", "Starhop")]),
            #"  <COLLECTION Entries="\#(collection.count)">"#,
        ]
        for song in collection {
            lines.append("    " + element("TRACK", trackAttributes(song, id: trackIDs[song.id] ?? 0, options)))
        }
        lines.append("  </COLLECTION>")
        lines.append("  <PLAYLISTS>")
        lines.append(#"    <NODE Type="0" Name="ROOT" Count="1">"#)
        let playlist = [("Name", set.name), ("Type", "1"), ("KeyType", "0"), ("Entries", String(set.rows.count))]
        if set.rows.isEmpty {
            lines.append("      " + element("NODE", playlist))
        } else {
            lines.append("      " + element("NODE", playlist, closed: false))
            for row in set.rows {
                lines.append("        " + element("TRACK", [("Key", String(trackIDs[row.song.id] ?? 0))]))
            }
            lines.append("      </NODE>")
        }
        lines.append("    </NODE>")
        lines.append("  </PLAYLISTS>")
        lines.append("</DJ_PLAYLISTS>")
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Tracks

    private static func trackAttributes(_ song: Song, id: Int, _ options: Options) -> [(String, String)] {
        let seconds = song.durationMs.flatMap { $0 > 0 ? Int(JSMath.round(Double($0) / 1000)) : nil } ?? 0
        var attributes: [(String, String)] = [
            ("TrackID", String(id)),
            ("Name", song.title),
            ("Artist", song.artist),
            ("Composer", ""),
            ("Album", song.album),
            ("Grouping", ""),
            ("Genre", song.genres.joined(separator: ", ")),
            ("Kind", ""),
            ("Size", "0"),
            ("TotalTime", String(seconds)),
            ("DiscNumber", "0"),
            ("TrackNumber", "0"),
            ("Year", String(song.releaseDate.map(ExportText.year) ?? 0)),
            ("AverageBpm", ExportText.fixed(ExportText.bpm(song) ?? 0, decimals: 2)),
            ("DateAdded", ExportText.day(song.addedAt, in: options.timeZone)),
            ("BitRate", "0"),
            ("SampleRate", "0"),
            ("Comments", ""),
            ("PlayCount", "0"),
            ("Rating", "0"),
        ]
        if let file = options.fileLocations[song.id] {
            attributes.append(("Location", location(of: file)))
        }
        attributes += [
            ("Remixer", ""),
            ("Tonality", song.effectiveKey.map(tonality) ?? ""),
            ("Label", ""),
            ("Mix", ""),
        ]
        return attributes
    }

    /// The key in rekordbox's classic notation: ASCII, flats everywhere except F sharp, minor keys with an
    /// "m". C sharp minor is "Dbm" and G sharp minor "Abm", as rekordbox 6.8 writes them. (This differs
    /// from `Camelot.musicalName`, which spells those two with sharps and uses the ♭ and ♯ symbols.)
    public static func tonality(_ key: MusicalKey) -> String {
        let names = key.mode == .major ? majorNames : minorNames
        return names[key.tonic]
    }

    private static let majorNames = ["C", "Db", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]
    private static let minorNames = ["Cm", "Dbm", "Dm", "Ebm", "Em", "Fm", "F#m", "Gm", "Abm", "Am", "Bbm", "Bm"]

    /// How rekordbox writes where a file is: `file://localhost/` and the absolute path, percent-encoded
    /// (spaces as `%20`; the parentheses in "(Original Mix)" stay).
    public static func location(of file: URL) -> String {
        let path = file.standardizedFileURL.path
        let encoded = path.addingPercentEncoding(withAllowedCharacters: .rekordboxPath) ?? path
        return "file://localhost" + (encoded.hasPrefix("/") ? "" : "/") + encoded
    }

    // MARK: - XML

    private static func element(_ name: String, _ attributes: [(String, String)], closed: Bool = true) -> String {
        let text = attributes.map { #"\#($0.0)="\#(escaped($0.1))""# }.joined(separator: " ")
        return "<\(name) \(text)" + (closed ? "/>" : ">")
    }

    /// Text for an attribute value. `&`, `<`, `>` and `"` become entities, and tab, line feed and carriage
    /// return become character references, since a parser would turn them into spaces. Scalars XML 1.0 has
    /// no room for (controls other than those three, and U+FFFE and U+FFFF) are dropped.
    static func escaped(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar {
            case "&": out.append(contentsOf: "&amp;".unicodeScalars)
            case "<": out.append(contentsOf: "&lt;".unicodeScalars)
            case ">": out.append(contentsOf: "&gt;".unicodeScalars)
            case "\"": out.append(contentsOf: "&quot;".unicodeScalars)
            case "\t": out.append(contentsOf: "&#9;".unicodeScalars)
            case "\n": out.append(contentsOf: "&#10;".unicodeScalars)
            case "\r": out.append(contentsOf: "&#13;".unicodeScalars)
            default:
                if scalar.value < 0x20 || scalar.value == 0xFFFE || scalar.value == 0xFFFF { continue }
                out.append(scalar)
            }
        }
        return String(out)
    }
}

private extension CharacterSet {
    /// What rekordbox leaves unescaped in a `Location`: the unreserved characters, the sub-delimiters other
    /// than the ones that would break a URL's path, and the slash. Everything else (space, quote, `#`, `%`,
    /// `?`, non-ASCII) is escaped.
    static let rekordboxPath: CharacterSet = {
        var set = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        set.insert(charactersIn: "-._~/:@!$&'()*+,;=")
        return set
    }()
}
