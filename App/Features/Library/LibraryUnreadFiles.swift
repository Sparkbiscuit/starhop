import StarhopCore
import StarhopStore
import SwiftUI

/// Music files that couldn't be read, as the Library shows them (docs/design/analyzer-states.md, 16): the
/// songs whose file failed (copy-protected, damaged, too long, not found; not "no tempo", which was read,
/// and not "in iCloud", which waits), each one's short reason, and whether the notice has anything new.
@MainActor
struct UnreadFiles {
    /// The live songs whose file failed, in the library's order.
    var songs: [Song] = []
    /// Each one's reason, by song ID: "File not found".
    var reasons: [String: LocalizedStringResource] = [:]
    /// A failure the notice hasn't shown yet.
    var hasUnnoticed = false

    init(songs all: [Song], files: FullTrackQueue?) {
        // Most libraries have no files on this device: nothing to look at.
        guard let files, !files.files.isEmpty else { return }
        for song in all {
            guard let state = files.fileState(for: song), state.isFailure else { continue }
            songs.append(song)
            reasons[song.id] = FileStateWords.reason(state)
            if !hasUnnoticed, files.isUnnoticedFailure(song) { hasUnnoticed = true }
        }
    }

    /// The notice shows once the run that read the files is over, while a failure is new to him. It never
    /// comes back for the same files: opening or dismissing it marks them seen.
    func showsNotice(files: FullTrackQueue?) -> Bool {
        hasUnnoticed && (files?.visibleRemaining ?? 0) == 0
    }
}

/// The reason after the artist in the Couldn't Read list: "· File not found". The caller colours it.
struct LibraryFileReason: View {
    let reason: LocalizedStringResource
    /// Off where it sits on a line of its own (the stacked row at accessibility sizes).
    var leadingDot = true

    var body: some View {
        Text(verbatim: (leadingDot ? "· " : "") + String(localized: reason))
            .font(.subheadline)
            .lineLimit(1)
    }
}

/// The notice's words for VoiceOver: one button, "3 files couldn't be read, Show".
private func noticeLabel(_ count: Int) -> String {
    String(localized: .fileFailedCount(count)) + ", " + String(localized: .fileShow)
}

/// The iPhone's notice: a row above the songs, as Ideas is, with its height and inset: `waveform.slash` in
/// `ink2`, "3 files couldn't be read", and the disclosure chevron. A tap opens the list of them.
struct LibraryFilesNoticeRow: View {
    let count: Int
    let open: () -> Void

    @ScaledMetric(relativeTo: .body) private var glyphSize: CGFloat = 17
    @ScaledMetric(relativeTo: .body) private var glyphColumn: CGFloat = 28

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                Image(systemName: "waveform.slash")
                    .font(.system(size: glyphSize))
                    .foregroundStyle(Color.ink2)
                    .frame(width: glyphColumn)
                    .accessibilityHidden(true)
                Text(.fileFailedCount(count))
                    .font(.body)
                    .foregroundStyle(.primary)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.ink3)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: noticeLabel(count)))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("library.filesNotice")
    }
}

/// The iPad's and the Mac's notice: a slim bar over the table, the Fits token's look: the glyph and the
/// words, then Show in `goldText`, and a ✕ that dismisses it.
struct LibraryFilesNoticeBar: View {
    let count: Int
    let open: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(action: open) {
                HStack(spacing: 6) {
                    Image(systemName: "waveform.slash")
                        .foregroundStyle(Color.ink2)
                    Text(.fileFailedCount(count))
                        .foregroundStyle(Color.primary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(.fileShow)
                        .foregroundStyle(Color.goldText)
                }
                .font(.subheadline.weight(.semibold))
                .padding(.vertical, 4)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: noticeLabel(count)))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("library.filesNotice")
            Button(action: dismiss) {
                Image(systemName: "xmark.circle.fill")
                    .font(.body)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.ink2)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -4)
            .accessibilityLabel(Text(.fileDismiss))
            .accessibilityIdentifier("library.filesNotice.dismiss")
        }
        .padding(.leading, 12)
        .frame(minHeight: 36)
        .background(Color.surface2, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.hairline) }
        .accessibilityElement(children: .contain)
    }
}

/// The Couldn't Read filter, on screen: "Couldn't Read · 3" in a capsule, and the Fits token's button that
/// shows every song again.
struct LibraryUnreadToken: View {
    let count: Int

    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "waveform.slash")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.ink2)
                .accessibilityHidden(true)
            Text(.fileFilterToken(count))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.primary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 4)
            Button {
                app.showsUnreadFiles = false
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.body)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Color.ink2)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, -4)
            .accessibilityLabel(Text(.libraryFitsClear))
            .accessibilityIdentifier("library.unread.clear")
        }
        .padding(.leading, 12)
        .frame(minHeight: 36)
        .background(Color.surface2, in: Capsule())
        .overlay { Capsule().strokeBorder(Color.hairline) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("library.unread")
    }
}
