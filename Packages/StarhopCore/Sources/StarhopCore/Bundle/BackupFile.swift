import Foundation

/// The apps whose library files Starhop reads, by the file's `app` key.
public enum BackupApp: String, Sendable, Hashable, CaseIterable {
    /// The web prototype, which writes `.segue.json` bundles.
    case segue
    /// The native app, which writes `.starhop.json` backups.
    case starhop

    /// The bundle version each app writes.
    public var version: Int {
        switch self {
        case .segue: 1
        case .starhop: 2
        }
    }
}

/// Why a file couldn't be read as a library. Values only: the app words each case from its string catalog.
public enum BackupFileError: Error, Sendable, Hashable {
    /// The data isn't a JSON object.
    case notJSONObject
    /// The object has no `app` text, so it isn't a library file.
    case missingApp
    /// The `app` key names something other than `segue` or `starhop`.
    case unknownApp(String)
    /// A known app with a version this build doesn't read. A newer `starhop` version means the file came
    /// from a newer Starhop; nil means the version was missing.
    case unsupportedVersion(BackupApp, Int?)
    /// The app and version check out, but the records don't have the expected shape. The coding path says
    /// where, for logs.
    case malformed(codingPath: [String])
}

/// A library file, checked and decoded: a web bundle (version 1) or a native backup (version 2).
public enum BackupFile: Sendable, Hashable {
    case web(WebBundle)
    case native(StarhopBackup)

    /// Checks that `data` is a JSON object whose `app` key is `segue` or `starhop` with that app's version,
    /// then decodes it.
    public static func read(_ data: Data) throws(BackupFileError) -> BackupFile {
        let header: Header
        do {
            header = try JSONDecoder().decode(Header.self, from: data)
        } catch {
            throw .notJSONObject
        }
        guard let appName = header.app else { throw .missingApp }
        guard let app = BackupApp(rawValue: appName) else { throw .unknownApp(appName) }
        guard header.version == app.version else { throw .unsupportedVersion(app, header.version) }

        do {
            switch app {
            case .segue:
                return .web(try JSONDecoder().decode(WebBundle.self, from: data))
            case .starhop:
                return .native(try BackupJSON.makeDecoder().decode(StarhopBackup.self, from: data))
            }
        } catch let error as DecodingError {
            throw .malformed(codingPath: error.codingPathDescription)
        } catch {
            throw .malformed(codingPath: [])
        }
    }

    public var app: BackupApp {
        switch self {
        case .web: .segue
        case .native: .starhop
        }
    }

    /// The file's records as native values. `analysisSource` applies to a web bundle's `analysis` values
    /// only (see `WebBundle.analysisSource(forFileName:)`); a native backup carries its own sources.
    public func snapshot(analysisSource: ValueSource = .web) -> LibrarySnapshot {
        switch self {
        case let .web(bundle): bundle.snapshot(analysisSource: analysisSource)
        case let .native(backup): backup.snapshot
        }
    }
}

/// Just the two keys that say what a file is. Each is read on its own, so a wrong type reads as missing.
private struct Header: Decodable {
    let app: String?
    let version: Int?

    enum CodingKeys: String, CodingKey {
        case app, version
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        app = try? c.decodeIfPresent(String.self, forKey: .app)
        version = try? c.decodeIfPresent(Int.self, forKey: .version)
    }
}

private extension DecodingError {
    var codingPathDescription: [String] {
        let path: [any CodingKey] = switch self {
        case let .typeMismatch(_, context), let .valueNotFound(_, context),
             let .keyNotFound(_, context), let .dataCorrupted(context):
            context.codingPath
        @unknown default:
            []
        }
        var names = path.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }
        if case let .keyNotFound(key, _) = self {
            names.append(key.stringValue)
        }
        return names
    }
}
