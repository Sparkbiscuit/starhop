import Foundation

/// A file the user picked, dropped or opened, with its security scope held for as long as anything holds
/// this. The scope starts when it's made and stops when the last reference goes, so a music file stays
/// readable from reading its tags, through the review, until its whole-file reading is done, and is let go
/// exactly once whatever path it takes (imported, skipped, or the review closed).
///
/// A file found again from its bookmark on a later launch (StarhopStore's `FileBookmarks`) is held the same
/// way, only while it's read.
///
/// A file inside a folder the user picked or dropped has no scope of its own: the folder's covers it. It
/// holds the folder's `ScopedFile`, so the folder's scope lasts as long as any file from it is held, and is
/// let go with the last.
public final class ScopedFile: Sendable {
    public let url: URL
    /// False for a URL that needed no scope (a file inside the app's own container, a test's file), and for
    /// a file held through its folder's.
    public let isScoped: Bool
    /// The folder this file is inside, whose scope covers it.
    private let folder: ScopedFile?

    public init(_ url: URL) {
        self.url = url
        isScoped = url.startAccessingSecurityScopedResource()
        folder = nil
    }

    /// A file inside `folder`, readable for as long as the folder's scope is held, which this holds on to.
    public init(_ url: URL, inside folder: ScopedFile) {
        self.url = url
        isScoped = false
        self.folder = folder
    }

    /// Whether this file's folder's scope is held through it.
    public var holdsFolder: Bool {
        folder != nil
    }

    deinit {
        if isScoped { url.stopAccessingSecurityScopedResource() }
    }
}
