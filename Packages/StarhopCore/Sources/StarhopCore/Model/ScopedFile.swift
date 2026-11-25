import Foundation

/// A file the user picked, dropped or opened, with its security scope held for as long as anything holds
/// this. The scope starts when it's made and stops when the last reference goes, so a music file stays
/// readable from reading its tags, through the review, until its whole-file reading is done, and is let go
/// exactly once whatever path it takes (imported, skipped, or the review closed).
///
/// A file found again from its bookmark on a later launch (StarhopStore's `FileBookmarks`) is held the same
/// way, only while it's read.
public final class ScopedFile: Sendable {
    public let url: URL
    /// False for a URL that needed no scope (a file inside the app's own container, a test's file).
    public let isScoped: Bool

    public init(_ url: URL) {
        self.url = url
        isScoped = url.startAccessingSecurityScopedResource()
    }

    deinit {
        if isScoped { url.stopAccessingSecurityScopedResource() }
    }
}
