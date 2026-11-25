import Foundation

/// Making and resolving the bookmarks that let a music file be read again on a later launch
/// (docs/plans/analyzer.md, step 5). `system` is the real thing; tests pass their own.
///
/// - **The Mac:** security-scoped and read-only (`withSecurityScope`, `securityScopeAllowOnlyReadAccess`),
///   which the sandbox allows with `com.apple.security.files.bookmarks.app-scope`. An ad hoc build
///   (`CODE_SIGN_IDENTITY=-`) carries no entitlements file; there a bookmark that can't be made is nil, and
///   the file is read only while its import holds it, as before bookmarks. Nothing is shown and nothing
///   asks.
/// - **iPhone and iPad:** a plain bookmark made inside the file's security scope carries the scope; it's
///   resolved without starting it (`withoutImplicitStartAccessing`), so `ScopedFile` starts and stops it
///   exactly once.
/// - **Resolving** never shows UI or mounts a volume. A file that can't be resolved, doesn't exist, or sits in
///   the Trash is not found. One in iCloud that isn't downloaded is asked to download and waits.
public struct FileBookmarks: Sendable {
    public enum Resolution: Sendable, Hashable {
        /// The file is there. `refreshed` is a new bookmark when the old one was stale (the file moved or was
        /// renamed), made while its scope was held.
        case found(URL, refreshed: Data?)
        case notFound
        /// In iCloud and not downloaded yet; a download has been asked for.
        case inCloud
    }

    /// Makes a bookmark for a file whose scope the caller holds. Nil when none can be made.
    public var make: @Sendable (URL) -> Data?
    /// Resolves a bookmark. Starts and stops the file's scope itself, only for as long as it looks.
    public var resolve: @Sendable (Data) -> Resolution

    public init(make: @escaping @Sendable (URL) -> Data?, resolve: @escaping @Sendable (Data) -> Resolution) {
        self.make = make
        self.resolve = resolve
    }

    public static let system = FileBookmarks(make: SystemBookmarks.make, resolve: SystemBookmarks.resolve)

    /// Where the file was when the bookmark was made, read from the bookmark without resolving it, so it
    /// works for a file that's gone: Locate File's picker opens in that folder. Nil for data that isn't a
    /// bookmark.
    public static func storedURL(_ data: Data) -> URL? {
        let values = URL.resourceValues(forKeys: [.pathKey], fromBookmarkData: data)
        return values?.path.map { URL(fileURLWithPath: $0) }
    }
}

enum SystemBookmarks {
    #if os(macOS)
    static let creation: URL.BookmarkCreationOptions = [.withSecurityScope, .securityScopeAllowOnlyReadAccess]
    static let resolution: URL.BookmarkResolutionOptions = [.withSecurityScope, .withoutUI, .withoutMounting, .withoutImplicitStartAccessing]
    #else
    static let creation: URL.BookmarkCreationOptions = []
    static let resolution: URL.BookmarkResolutionOptions = [.withoutUI, .withoutMounting, .withoutImplicitStartAccessing]
    #endif

    @Sendable
    static func make(_ url: URL) -> Data? {
        try? url.bookmarkData(options: creation, includingResourceValuesForKeys: nil, relativeTo: nil)
    }

    @Sendable
    static func resolve(_ data: Data) -> FileBookmarks.Resolution {
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: resolution, relativeTo: nil, bookmarkDataIsStale: &isStale) else {
            return .notFound
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // A file moved to the Trash still resolves; it's been thrown away.
        if url.pathComponents.contains(".Trash") { return .notFound }
        let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey])
        if values?.isUbiquitousItem == true, values?.ubiquitousItemDownloadingStatus == .notDownloaded {
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            return .inCloud
        }
        guard (try? url.checkResourceIsReachable()) == true else { return .notFound }
        return .found(url, refreshed: isStale ? make(url) : nil)
    }
}
