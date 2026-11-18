import Foundation

/// The links into Starhop from outside a window, as `starhop://` URLs (the scheme is registered in
/// project.yml): Jot a Transition, Booth and the Star Map, which the widgets open (Booth's Live Activity
/// opens Booth too), and a song's page or a transition, which is what a Spotlight result names
/// (`SpotlightIndexer` uses the link as the item's identifier).
///
/// - `starhop://jot`
/// - `starhop://booth`: Booth, on the night in progress or its empty state
/// - `starhop://map`: the Star Map
/// - `starhop://listen`: Jot, with From already listening (docs/design/listen.md)
/// - `starhop://song?id=<song ID>`
/// - `starhop://transition?id=<transition ID>`
///
/// IDs ride in the query, so any character in one survives the trip. The app and the widget extension
/// both compile this file. A link only opens something: none of them saves or changes anything.
enum StarhopLink: Hashable, Sendable {
    case jot
    case booth
    case map
    case listen
    case song(String)
    case transition(String)

    static let scheme = "starhop"

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .jot:
            components.host = "jot"
        case .booth:
            components.host = "booth"
        case .map:
            components.host = "map"
        case .listen:
            components.host = "listen"
        case let .song(id):
            components.host = "song"
            components.queryItems = [URLQueryItem(name: "id", value: id)]
        case let .transition(id):
            components.host = "transition"
            components.queryItems = [URLQueryItem(name: "id", value: id)]
        }
        // A scheme, a plain host and query items always make a URL.
        return components.url ?? URL(filePath: "/")
    }

    /// The link a URL names, or nil for anything else (a file, another scheme, an unknown host, no ID).
    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased() else { return nil }
        let id = components.queryItems?.first { $0.name == "id" }?.value
        switch host {
        case "jot":
            self = .jot
        case "booth":
            self = .booth
        case "map":
            self = .map
        case "listen":
            self = .listen
        case "song":
            guard let id, !id.isEmpty else { return nil }
            self = .song(id)
        case "transition":
            guard let id, !id.isEmpty else { return nil }
            self = .transition(id)
        default:
            return nil
        }
    }

    /// The link a string names, such as a Spotlight item's identifier.
    init?(string: String) {
        guard let url = URL(string: string) else { return nil }
        self.init(url: url)
    }
}
