import Foundation

/// The links into Starhop from outside a window, as `starhop://` URLs (the scheme is registered in
/// project.yml): Jot a Transition, Booth, Listen, the Star Map and Add Songs, which the widgets and
/// controls open (Booth's Live Activity opens Booth too), and a song's page or a transition, which is what
/// a Spotlight result names (`SpotlightIndexer` uses the link as the item's identifier).
///
/// - `starhop://jot`
/// - `starhop://jot?from=<song ID>&into=<song ID>`: Jot with both songs filled, as Try Next opens it
/// - `starhop://booth`: Booth, on the night in progress or its empty state
/// - `starhop://listen`: Jot with From already listening (docs/design/listen.md)
/// - `starhop://map`: the Star Map
/// - `starhop://import`: Add Songs
/// - `starhop://plans`: the plans sheet (the Mac's About panel's See Plans)
/// - `starhop://song?id=<song ID>`
/// - `starhop://transition?id=<transition ID>`
/// - `https://christoforakis.com/starhop/s#v1.<payload>`: a shared set or path (docs/design/share-links.md), as a
///   universal link or pasted; the app reads the payload (StarhopCore's `SharedLink`) and offers to add it.
///
/// IDs ride in the query, so any character in one survives the trip. The app and the widget extension
/// both compile this file. A link only opens something: none of them saves or changes anything.
enum StarhopLink: Hashable, Sendable {
    case jot
    /// Jot with From and Into filled: the Try Next widget's pair.
    case jotPair(from: String, into: String)
    case booth
    case listen
    case map
    case addSongs
    case plans
    case song(String)
    case transition(String)
    /// A share link, as it came: the shared sheet reads what it holds.
    case shared(URL)

    static let scheme = "starhop"

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .jot:
            components.host = "jot"
        case let .jotPair(from, into):
            components.host = "jot"
            components.queryItems = [URLQueryItem(name: "from", value: from), URLQueryItem(name: "into", value: into)]
        case .booth:
            components.host = "booth"
        case .listen:
            components.host = "listen"
        case .map:
            components.host = "map"
        case .addSongs:
            components.host = "import"
        case .plans:
            components.host = "plans"
        case let .song(id):
            components.host = "song"
            components.queryItems = [URLQueryItem(name: "id", value: id)]
        case let .transition(id):
            components.host = "transition"
            components.queryItems = [URLQueryItem(name: "id", value: id)]
        case let .shared(url):
            return url
        }
        // A scheme, a plain host and query items always make a URL.
        return components.url ?? URL(filePath: "/")
    }

    /// The link a URL names, or nil for anything else (a file, another scheme, an unknown host, no ID).
    init?(url: URL) {
        if Self.isShareLink(url) {
            self = .shared(url)
            return
        }
        guard url.scheme?.lowercased() == Self.scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased() else { return nil }
        func value(_ name: String) -> String? {
            components.queryItems?.first { $0.name == name }?.value.flatMap { $0.isEmpty ? nil : $0 }
        }
        let id = value("id")
        switch host {
        case "jot":
            // Both songs or neither: half a pair opens Jot as it always does.
            if let from = value("from"), let into = value("into") {
                self = .jotPair(from: from, into: into)
            } else {
                self = .jot
            }
        case "booth":
            self = .booth
        case "listen":
            self = .listen
        case "map":
            self = .map
        case "import":
            self = .addSongs
        case "plans":
            self = .plans
        case "song":
            guard let id else { return nil }
            self = .song(id)
        case "transition":
            guard let id else { return nil }
            self = .transition(id)
        default:
            return nil
        }
    }

    /// A share link's address, `/starhop/s` on christoforakis.com (or www.), whatever its fragment holds: as
    /// StarhopCore's `SharedLink.isShareLink`, which the widgets don't link.
    private static func isShareLink(_ url: URL) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = components.host?.lowercased(), host == "christoforakis.com" || host == "www.christoforakis.com"
        else { return false }
        let path = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        return path.lowercased() == "/starhop/s"
    }

    /// The link a string names, such as a Spotlight item's identifier.
    init?(string: String) {
        guard let url = URL(string: string) else { return nil }
        self.init(url: url)
    }
}
