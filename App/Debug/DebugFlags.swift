#if DEBUG
import Foundation

/// The `-StarhopX value` launch flags, read in one place (Lagoon Air's DebugFlags). They come from the
/// process arguments first and fall back to UserDefaults, since on newer simulators the arguments don't
/// always reach UserDefaults. Debug builds only.
///
/// Every flag the app reads is listed in `DebugLaunch`; add new ones there.
enum DebugFlags {
    /// The value after `-<key>`, or the UserDefaults value, or nil.
    static func string(_ key: String, arguments: [String] = ProcessInfo.processInfo.arguments,
                       defaults: UserDefaults = .standard) -> String? {
        if let index = arguments.firstIndex(of: "-\(key)"), index + 1 < arguments.count {
            return arguments[index + 1]
        }
        return defaults.string(forKey: key)
    }

    /// YES, 1 or true (any case) is on; a missing flag or anything else is off.
    static func bool(_ key: String, arguments: [String] = ProcessInfo.processInfo.arguments,
                     defaults: UserDefaults = .standard) -> Bool {
        guard let value = string(key, arguments: arguments, defaults: defaults)?.lowercased() else { return false }
        return value == "yes" || value == "1" || value == "true"
    }

    static func double(_ key: String, arguments: [String] = ProcessInfo.processInfo.arguments,
                       defaults: UserDefaults = .standard) -> Double? {
        string(key, arguments: arguments, defaults: defaults).flatMap(Double.init)
    }

    /// `-StarhopDemoStore YES`: the store-screenshot library (`DemoStore`). It opens its own scratch database,
    /// and the background work that would go looking for its songs stays off.
    static var isDemoStore: Bool { bool("StarhopDemoStore") }

    /// This launch opens a scratch database, not `Library.sqlite`: `-StarhopScratch YES`, or the demo store.
    /// Scratch launches keep their Booth night apart, and leave Spotlight, the widget and sync alone.
    static var isScratch: Bool { bool("StarhopScratch") || isDemoStore }

    /// `-<key> 900x600` as a size.
    static func size(_ key: String) -> CGSize? {
        let parts = string(key)?.lowercased().split(separator: "x").compactMap { Double($0) } ?? []
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }
}
#endif
