import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// How much room the iPad and Mac Map toolbar leaves its title, so the subtitle shows only where it fits on
/// one line, never cut (docs/design/m1-network.md, the title and subtitle). The bar's order is
/// [Back Forward] [title] … [Tree | Network] [Show] [Fit Map, Go to Song, Inspector]; the room is what's left
/// of the bar's width once the items and their gaps are taken out, with the items' words measured in the
/// bar's fonts and their chrome as measured on the 11-inch iPad's shots (and estimated on the Mac).
@MainActor
enum MapToolbarRoom {
    /// The inspector's width while it's open (its ideal width): the toolbar runs on over it.
    static let inspectorWidth: CGFloat = 360

    #if os(macOS)
    /// The bar's ends, back and forward, the gaps round the title and between capsules, one button in the
    /// trailing group, a segment's padding, Show's chrome round its words, and Show as an icon.
    private static let ends: CGFloat = 40
    private static let backForward: CGFloat = 72
    private static let gap: CGFloat = 16
    private static let button: CGFloat = 40
    private static let symbolSegment: CGFloat = 40
    private static let segmentPadding: CGFloat = 24
    private static let showChrome: CGFloat = 40
    private static let showIcon: CGFloat = 44
    private static let itemFont = NSFont.systemFont(ofSize: 13)
    private static let subtitleFont = NSFont.systemFont(ofSize: 12)
    private static let titleFont = NSFont.systemFont(ofSize: 15, weight: .bold)
    /// The Mac's sidebar button lives in the sidebar's column.
    private static let sidebarButton: CGFloat = 0
    /// More, Jot, Search and the inspector beyond the control, with their gaps and the bar's end.
    private static let trailingItems: CGFloat = 4 * button + 2 * gap + ends
    #else
    private static let ends: CGFloat = 24
    private static let backForward: CGFloat = 96
    private static let gap: CGFloat = 12
    private static let button: CGFloat = 56
    private static let symbolSegment: CGFloat = 42
    private static let segmentPadding: CGFloat = 32
    private static let showChrome: CGFloat = 48
    private static let showIcon: CGFloat = 56
    private static let itemFont = UIFont.systemFont(ofSize: 17)
    /// The subtitle's font, a size up from what the bar draws, so a near miss counts as a miss.
    private static let subtitleFont = UIFont.systemFont(ofSize: 15)
    private static let titleFont = UIFont.systemFont(ofSize: 17, weight: .semibold)
    /// Show Sidebar at the bar's leading edge, with its gap (44 and 8 on the 11-inch iPad's shots).
    private static let sidebarButton: CGFloat = 52
    /// More, then Jot, Search and the inspector in one capsule, with their gaps and the bar's end (232 on the
    /// 11-inch iPad's shots).
    private static let trailingItems: CGFloat = 232
    #endif

    /// The room between back and forward and the switch, for a bar `barWidth` wide. `switchTitles` are the
    /// segments' words, or nil when they show symbols; `showTitle` is Show's, or nil when it shows its icon.
    static func titleRoom(barWidth: CGFloat, switchTitles: [String]?, showTitle: String?) -> CGFloat {
        let switchWidth = switchTitles.map { titles in
            titles.reduce(0) { $0 + width($1, font: itemFont) + segmentPadding }
        } ?? 2 * symbolSegment
        let showWidth = showTitle.map { width($0, font: itemFont) + showChrome } ?? showIcon
        let trailing = switchWidth + gap + showWidth + gap + 3 * button
        return barWidth - ends - backForward - 2 * gap - trailing
    }

    /// The room for the Star Map's title (docs/design/navigation.md, the toolbar): back and forward only in
    /// One Song, then the title, up to the view control in the middle of the bar (its segments' words,
    /// `viewTitles`). More, Add, Search and the inspector are on the far side of the control.
    ///
    /// The control sits centred only while the trailing items fit in the bar's other half; past that they
    /// push it toward the title, which is what cut "Star Map" to "S" in an iPad's narrow detail (usability-2
    /// gate, 1). So the room is the smaller of the centred and the pushed cases, and on iPad it keeps room for
    /// the leading Show Sidebar button, which shows whenever the sidebar is hidden.
    /// - Parameter trailingWord: a word among the trailing items (the sample sky's Use My Songs), which takes room.
    static func starMapTitleRoom(barWidth: CGFloat, hasHistory: Bool, viewTitles: [String], trailingWord: String? = nil) -> CGFloat {
        let control = viewTitles.reduce(0) { $0 + width($1, font: itemFont) + segmentPadding }
        let history = hasHistory ? backForward + gap : 0
        let word = trailingWord.map { width($0, font: itemFont) + gap } ?? 0
        // Centred, as measured on the 11-inch iPad's shots.
        let centred = barWidth / 2 - control / 2 - ends - history - gap
        // Pushed: everything else in the bar taken out, which only bites when the bar is narrow.
        let pushed = barWidth - trailingItems - word - gap - control - gap - (ends + sidebarButton + history)
        return min(centred, pushed)
    }

    /// What leaves the sample sky's iPad bar so its title and "Sample sky" stay (docs/design/sample-sky.md, the art
    /// director's rule): Go to Song first, then the view control.
    enum SampleGivesWay: Equatable {
        case nothing
        case goToSong
        case goToSongAndViewControl
    }

    #if os(iOS)
    /// The sample sky's iPad bar: [Show Sidebar] [Back Forward] title … [view control] [Use My Songs] [More] [Add
    /// Search Inspector]. iOS 26 leaves the title out before any item, so what doesn't leave it room gives way here, in
    /// the art director's order. Nothing gives way where everything fits: the 13-inch iPad upright beside the
    /// sidebar (752 across) keeps it all.
    static func sampleGivesWay(
        barWidth: CGFloat, showsSidebarButton: Bool, hasHistory: Bool, viewTitles: [String], trailingWord: String,
        title: String, subtitle: String
    ) -> SampleGivesWay {
        let titleColumn = max(width(title, font: titleFont), width(subtitle, font: barSubtitleFont))
        let leadingItems = (showsSidebarButton ? sidebarButton : 0) + (hasHistory ? backForward + gap : 0)
        let word = width(trailingWord, font: itemFont) + Sample.wordGap
        let control = viewTitles.reduce(0) { $0 + width($1, font: itemFont) + segmentPadding }
            + Sample.controlChrome + Sample.controlGap
        let withoutControl = Sample.titleLead + leadingItems + titleColumn + Sample.titleGap + word + trailingItems
        if withoutControl + control <= barWidth { return .nothing }
        if withoutControl + control - Sample.capsuleButton <= barWidth { return .goToSong }
        return .goToSongAndViewControl
    }

    /// The sample sky's bar as measured on the 11-inch iPad on iPadOS 26.5 and the 13-inch on 27.2 (2026-12-02):
    /// the title 11 to 21 in from the sidebar; the view control 256 wide for 153 of words, then 14 to 22 to Use My
    /// Songs, 14 to 17 from it to More; each of the capsule's buttons 55.
    private enum Sample {
        static let titleLead: CGFloat = 16
        /// The least room between the title and the view control counted on before iOS 26 leaves the title
        /// out: the 13-inch kept its title with 33 on 27.2.
        static let titleGap: CGFloat = 24
        static let controlChrome: CGFloat = 8
        static let controlGap: CGFloat = 18
        static let wordGap: CGFloat = 16
        static let capsuleButton: CGFloat = 55
    }
    /// The subtitle's font as the bar draws it.
    private static let barSubtitleFont = UIFont.systemFont(ofSize: 13)
    #endif

    /// Whether `subtitle` fits on one line in `room`. The title takes what it needs on its own line above.
    static func fits(_ subtitle: String, in room: CGFloat) -> Bool {
        room > 0 && width(subtitle, font: subtitleFont) <= room
    }

    /// Whether `title` fits whole in `room`.
    static func fits(title: String, in room: CGFloat) -> Bool {
        room > 0 && width(title, font: titleFont) <= room
    }

    #if os(macOS)
    private static func width(_ text: String, font: NSFont) -> CGFloat {
        measure(text, font: font)
    }
    #else
    private static func width(_ text: String, font: UIFont) -> CGFloat {
        measure(text, font: font)
    }
    #endif

    private static func measure(_ text: String, font: Any) -> CGFloat {
        ceil(NSAttributedString(string: text, attributes: [.font: font])
            .boundingRect(
                with: CGSize(width: Double.greatestFiniteMagnitude, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin], context: nil
            )
            .width)
    }
}
