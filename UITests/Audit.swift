import UIKit
import XCTest

/// A real issue the audit finds that belongs to another part of the work (UITests/README.md, Known
/// issues). It's recorded as an expected failure, so a run stays green while it's open and still says so;
/// once it's fixed, the run prints "known issue not seen" and the entry can go.
struct KnownIssue {
    enum Place {
        /// The iPad Library's table, or no element named (the table's cells are the ones the audit
        /// loses track of).
        case table
        /// The iPad sidebar.
        case sidebar
        /// The iPad inspector, beside the table.
        case inspector
        /// Inside a navigation bar, bar buttons and titles the system draws.
        case navigationBar
        /// An element whose whole label matches the regular expression, wherever it is.
        case labels(String)
        /// The same, or an element the audit couldn't name: it names one text on one run and not on the
        /// next, as it does for a chip's artists (JotChip).
        case labelsOrUnnamed(String)
        /// An element whose accessibility identifier matches the regular expression, wherever it is.
        case identifiers(String)
        /// The same, or an issue the audit can't tie to any element (its element is nil, so no identifier can
        /// say where it is).
        case identifiersOrUnnamed(String)
        /// An issue the audit can't tie to an element.
        case unnamed
        case anywhere
    }

    let name: String
    let types: XCUIAccessibilityAuditType
    let place: Place

    /// The iPad Library's table. Its rows, fixed columns and header grow with the text and the names wrap
    /// past the default size (no text overlaps or is cut at AX5 any more, gate round 3), but the audit still
    /// predicts clipping and partial Dynamic Type for cells at the default size, where a name keeps to one
    /// line and truncates beside the inspector by design, and for a few unnamed cells at AX5.
    static var libraryTable: KnownIssue {
        KnownIssue(name: "the iPad Library table at larger text sizes", types: [.textClipped, .dynamicType], place: .table)
    }

    /// The sidebar. Its count is `ink2` and the selected label a deeper gold now (gate round 3), and the
    /// column widens at accessibility sizes so "Map" and "Library" stay whole on screen; the audit still
    /// reports those two words as clipped, at every size. Contrast issues the audit can't name on these iPad
    /// screens count here too. With the inspector open beside the Library, the audit also reads the
    /// sidebar's system type ("Ideas", the "Sets" header, "All Sets") as partial Dynamic Type, as the column
    /// re-lays out between sizes (2026-11-18); the same words pass on the Map and the Library.
    ///
    /// Two more the audit can't name, since group F (31d9641) moved sync's status and About Starhop. At
    /// accessibility sizes they're the list's last rows and otherwise bars at the foot, so the rows the audit
    /// predicts clipped at larger sizes don't exist at the size it reports from: "Text clipped" with no
    /// element, on the Star Map's screens (2026-11-29; gone with group F's sidebar reverted, and with the
    /// bars kept at every size). And the Debug-only sync lines ("Sync: …", "Pending", "Last error") in the
    /// bar read as four "potentially inaccessible" texts with no element (Song; gone with either the bar or
    /// those lines taken away), so those count only while the lines are on screen.
    static var sidebar: KnownIssue {
        KnownIssue(name: "the iPad sidebar's words as the audit predicts them",
                   types: [.textClipped, .contrast, .dynamicType, .elementDetection], place: .sidebar)
    }

    /// The iPad inspector's song title (SongHeader, `.title3`, up to four lines, then unlimited at
    /// accessibility sizes, where the header stacks). The audit reads it as partial Dynamic Type while the
    /// header switches layout between sizes; DynamicTypeTests' Song page at AX5 shows it whole and grown.
    static var inspectorTitle: KnownIssue {
        KnownIssue(name: "the iPad inspector's song title as the audit reads it across sizes", types: .dynamicType, place: .inspector)
    }

    /// A navigation bar's title menu (`toolbarTitleMenu`: the set page's title with its Rename, Duplicate and
    /// Delete Set). UIKit draws the button around the title at the title's height, 18pt, and the audit finds
    /// its hit region too small; the app can't resize it.
    static var titleMenu: KnownIssue {
        KnownIssue(name: "the system's title menu button in a navigation bar", types: .hitRegion, place: .navigationBar)
    }

    /// The iPhone import sheet at the default size: a detent fitted to its content, which the audit predicts
    /// clips some unnamed elements at larger sizes. Every word wraps, and at accessibility sizes the tiles
    /// and buttons stack and the sheet scrolls (gate round 3); the iPad's sheet passes.
    static var importSheet: KnownIssue {
        KnownIssue(name: "the iPhone import sheet's fitted detent", types: .textClipped, place: .anywhere)
    }

    /// The key's code (KeyBadge) and the map's relation words. The code's size is set in points and scaled
    /// with Dynamic Type by `@ScaledMetric`; the map's line labels are `.caption2`, which keeps 11pt from the
    /// smallest size to the default (RelationWords); both grow at every larger size, and the audit reads
    /// either as partial Dynamic Type, as it reads Booth's (BoothTests). VoiceOver reads each as words ("2B,
    /// F sharp major", "down 1 on the wheel, up 15 percent"). The number forms ("Key +1", "≈+15%", "×1.2")
    /// are what the relation chips said before they became words (docs/design/rows.md, 3).
    static var chips: KnownIssue {
        KnownIssue(name: "key badges and relation chips, scaled by @ScaledMetric or .caption2", types: .dynamicType,
                   place: .labels(#"^([0-9]{1,2}[AB]|≈?(Key )?[+−][0-9]+(\.[0-9]+)?%?|×[0-9.]+)$"#))
    }

    /// The Ideas list's closing line, "Lines from your notes that aren't songs yet. Tap one to look for it."
    /// (usability-2, 5). It's `.subheadline` and grows with the text (its frame went 63, 68, then 72pt as the
    /// font changed), but the audit reads it as partial Dynamic Type as a section footer and as a plain row
    /// alike, with or without `fixedSize`. Matched on its whole words only.
    static var ideasLine: KnownIssue {
        KnownIssue(name: "the Ideas list's closing line, a text style the audit reads as partial", types: .dynamicType,
                   place: .labels(#"^Lines from your notes that aren't songs yet\. Tap one to look for it\.$"#))
    }

    /// The set page (SmokeTests.testOpenSet), failing since it was written and left to the page's owner
    /// (UITests/README.md, Known issues). Two of the audit's findings, each matched narrowly. (A third, the
    /// 3pt key-colour rails between songs listed with no description, went with the rails in the rows
    /// redesign, docs/design/rows.md, 2.)
    ///
    /// - 11 or 12 small hit regions the audit can't name, and on iPad four "potentially inaccessible" texts it
    ///   can't name either. The probe found no button under 44pt outside the navigation bar; it did find the
    ///   flow chart, one VoiceOver element that ignores its children, still listed child by child.
    static var setPageUnnamed: KnownIssue {
        KnownIssue(name: "the set page's unnamed small regions and texts", types: [.hitRegion, .elementDetection], place: .unnamed)
    }

    /// - Partial Dynamic Type on the flow chart's legend ("Energy", "BPM", `.caption2`, inside that one
    ///   element), and on the last rows the screen shows ("Add Songs…", the After heading), whose same text
    ///   styles pass higher up the page; on iPad, the After heading's contrast as it meets the screen's foot.
    static var setPageText: KnownIssue {
        KnownIssue(name: "the set page's chart legend and last rows as the audit reads them", types: [.dynamicType, .contrast],
                   place: .labels("^(Energy|BPM|Add Songs…|After .+)$"))
    }

    /// The iPad rekordbox review (FileImportTests): its "From Your History" section header, a plain List
    /// header holding the words and Select All or Select None, `.subheadline` both, which the audit reads as
    /// partial Dynamic Type; and three texts it predicts clipped but can't name. The iPhone's review passes
    /// the same audit. Not explained yet (2026-11-18); left to the import sheet's owner.
    static var fileReviewHeader: KnownIssue {
        KnownIssue(name: "the iPad file review's history header as the audit reads it", types: .dynamicType,
                   place: .labels("^(From Your History|Select All|Select None)$"))
    }

    static var fileReviewUnnamed: KnownIssue {
        KnownIssue(name: "the iPad file review's unnamed texts predicted clipped", types: .textClipped, place: .unnamed)
    }

    /// The iPhone's first launch: the audit predicts the two longest Add buttons, "Jot a Transition" and "Add
    /// from Apple Music…", clipped at larger sizes. Shot and measured at XXXL, AX-L and AX5 (a probe,
    /// 2026-11-18), both stayed whole: one line at XXXL, then they wrap and grow, and the empty state
    /// scrolls. On iPad, where the column needn't wrap, it passes.
    /// The plans screen's StoreKit controls (PlansScreenTests): `SubscriptionStoreView` draws the plans,
    /// their prices and the buttons pinned at the foot, and the audit predicts one of its texts clipped
    /// without naming it. Not ours to size; the AX5 shot (`plans-onboarding-ax5`) shows them whole. And
    /// Lifetime's `ProductView`, which at the default size scrolls under that pinned glass: the audit
    /// measures its name and price through the glass, though on screen above it they read white and gold on
    /// surface1. On iPad the Terms and Privacy line under it, measured the same way. And Lifetime's buy
    /// button, which StoreKit labels with its price alone: some runs the audit calls that not human-readable.
    /// On iPad, some runs, the pinned controls themselves (the plans' names, the trial line, Try It Free,
    /// Redeem Code) read as partial Dynamic Type and the trial line as clipped, three looks running; the
    /// iPad's AX5 shot (`plans-onboarding-ax5`) has every one of them at AX5 size, whole.
    static var storeKitControls: KnownIssue {
        KnownIssue(name: "StoreKit's own plans and Lifetime under them, as the audit reads them",
                   types: [.textClipped, .contrast, .sufficientElementDescription, .dynamicType],
                   place: .labelsOrUnnamed("^(Starhop Pro Lifetime|Starhop Pro Yearly|Starhop Pro Monthly|\\$79\\.99|Every Pro feature, paid once\\.|Terms of Service|Privacy Policy| and |Try It Free|Redeem Code|14 days free, then \\$29\\.99 per year)$"))
    }

    /// Onboarding's sky (OnboardingTests): a picture VoiceOver reads as one line (`onboarding.sky`), its stars
    /// and nameplates hidden from it, yet the audit still reads the nameplates' words (Tidewater on page 1, the
    /// three on page 3, the route's Now and Request). At accessibility sizes the sky shows its stars alone,
    /// since its nameplates would grow over the words beside it (the AX5 shots), and the audit reads that as
    /// text that stops growing or is cut. Some runs it predicts a star's name clipped without naming it (a
    /// name half under page 1's nameplate, say).
    static var onboardingSky: KnownIssue {
        KnownIssue(name: "onboarding's sky nameplates, hidden from VoiceOver, as the audit reads them", types: [.dynamicType, .textClipped],
                   place: .labelsOrUnnamed("^(Now|Request|Tidewater|Juno Ardell|Glasshouse|Mara Lindqvoss|Satellite Hearts|Lila Corvane|Kopf hoch, Kiez|Bolle & Matz|[0-9]{1,2}[AB]|[0-9]{2,3})$"))
    }

    static var firstLaunchButtons: KnownIssue {
        KnownIssue(name: "the iPhone's first-launch Add buttons as the audit predicts them", types: .textClipped,
                   place: .labels("^(Jot a Transition|Add from Apple Music…)$"))
    }

    func matches(_ type: XCUIAccessibilityAuditType, frame: CGRect?, label: String? = nil, identifier: String? = nil, on screen: Screen) -> Bool {
        guard types.contains(type) else { return false }
        switch place {
        case .anywhere:
            return true
        case let .labels(pattern):
            guard let label else { return false }
            return label.range(of: pattern, options: .regularExpression) != nil
        case let .labelsOrUnnamed(pattern):
            guard let label else { return true }
            return label.range(of: pattern, options: .regularExpression) != nil
        case let .identifiers(pattern):
            guard let identifier else { return false }
            return identifier.range(of: pattern, options: .regularExpression) != nil
        case let .identifiersOrUnnamed(pattern):
            guard let identifier else { return label == nil }
            return identifier.range(of: pattern, options: .regularExpression) != nil
        case .unnamed:
            return label == nil
        case .table:
            // The table's collection view runs under the sidebar, so what's in the sidebar is the sidebar's.
            guard let table = screen.table else { return false }
            return frame.map { screen.inside(table, $0) && !screen.inside(screen.sidebar, $0) } ?? true
        case .sidebar:
            guard let sidebar = screen.sidebar else { return false }
            if let frame { return screen.inside(sidebar, frame) }
            switch type {
            case .contrast, .textClipped: return true
            case .elementDetection: return screen.elements.contains { $0.identifier == "sync.debug" && screen.inside(sidebar, $0.frame) }
            default: return false
            }
        case .inspector:
            guard let minX = screen.inspectorMinX, let frame else { return false }
            return frame.minX >= minX
        case .navigationBar:
            guard let frame else { return false }
            return screen.elements.contains { $0.type == .navigationBar && $0.frame.contains(frame) }
        }
    }
}

@MainActor
extension StarhopUITestCase {
    /// Runs Apple's accessibility audit on the app as it stands and fails on every issue, except the false
    /// positives `falsePositive` names (each with why) and `known` issues, which are expected failures.
    /// `modal`: a sheet or popover is up, so what's behind it is out of VoiceOver's reach on purpose.
    ///
    /// `checkedAtAX5`: DynamicTypeTests opens this screen at AX5 and fails on any clipped or overlapping
    /// text there, so a clipping the audit only predicts, on an element it can't name, is left to it.
    func audit(_ app: XCUIApplication, _ name: String, known: [KnownIssue] = [], modal: Bool = false,
               checkedAtAX5: Bool = false, file: StaticString = #filePath, line: UInt = #line) throws {
        waitUntilKeyboardSteady(app)
        let screen = try screen(app)
        let unreadable = unreadableText(app, on: screen)
        var knownHits: [Int: [String]] = [:]
        var ignored: [String: Int] = [:]
        var unnamedHitRegions = 0
        // Dynamic Type findings are looked at again (below) before they count.
        var dynamicTypeFindings: [String] = []
        continueAfterFailure = true
        defer { continueAfterFailure = false }
        // By the time the audit reports them, the map's cards can sit a point or two from where the snapshot
        // above saw them (its camera easing in, or placing the focus again after the audit's own text-size
        // changes). The map's checks match frames within a point, so on 2026-11-29 (iPad, the map after the
        // import, three runs in thirteen) none of its texts were recognised, and its hidden stats and fixed-size
        // words failed as defects. So an issue with a frame the snapshot can't explain is tried again against
        // one taken after the audit, where the frames it reports are.
        var afterAudit: Screen?
        var explainedAfter = 0
        try app.performAccessibilityAudit { issue in
            let element = issue.element
            let frame = element?.frame
            let what = "\(issue.compactDescription) on '\(element?.label ?? "an unnamed element")'"
            if issue.auditType == .hitRegion && element == nil && screen.table != nil {
                unnamedHitRegions += 1
            }
            var screens = [screen]
            if frame != nil, screen.map != nil {
                if afterAudit == nil { afterAudit = try? self.screen(app) }
                if let afterAudit { screens.append(afterAudit) }
            }
            for (look, screen) in screens.enumerated() {
                if let why = self.falsePositive(issue, element: element, frame: frame, on: screen, modal: modal,
                                                checkedAtAX5: checkedAtAX5, unreadable: unreadable) {
                    ignored[why, default: 0] += 1
                    explainedAfter += look
                    return true
                }
                if let index = known.firstIndex(where: { $0.matches(issue.auditType, frame: frame, label: element?.label, identifier: element?.identifier, on: screen) }) {
                    knownHits[index, default: []].append(what)
                    explainedAfter += look
                    return true
                }
            }
            if issue.auditType == .dynamicType {
                dynamicTypeFindings.append(what)
                return true
            }
            print("AUDIT [\(name)] \(what) id=\(element?.identifier ?? "nil") \(frame.map { NSCoder.string(for: $0) } ?? "") \(element.map { "\($0.elementType.rawValue)" } ?? ""): \(issue.detailedDescription)")
            return false
        }
        // The audit changes the text size itself, and when the machine is busy the screen can still be
        // catching up with the change as it measures: twice on 2026-11-18, under heavy load, every plain label
        // in Jot ("From", "Into", "Best Matches", "Recently Added", the empty fields, Listen's own footnote)
        // read as partial Dynamic Type, in one audit and not in the next, on a view that didn't change. So a
        // Dynamic Type finding counts only if it comes back when the audit asks again on a settled screen, up
        // to twice. A label that really doesn't scale fails every time; a flake doesn't come back.
        var lookAgain = 0
        var cameBack = false
        while !dynamicTypeFindings.isEmpty, lookAgain < 2 {
            lookAgain += 1
            let last = lookAgain == 2
            print("AUDIT LOOKING AGAIN [\(name)] \(dynamicTypeFindings.count)× Dynamic Type: " + dynamicTypeFindings.prefix(4).joined(separator: "; "))
            dynamicTypeFindings = []
            pause(2)
            waitUntilKeyboardSteady(app)
            let settled = try self.screen(app)
            try app.performAccessibilityAudit(for: .dynamicType) { issue in
                let element = issue.element
                let frame = element?.frame
                let what = "\(issue.compactDescription) on '\(element?.label ?? "an unnamed element")'"
                if self.falsePositive(issue, element: element, frame: frame, on: settled, modal: modal,
                                      checkedAtAX5: checkedAtAX5, unreadable: nil) != nil
                    || known.contains(where: { $0.matches(issue.auditType, frame: frame, label: element?.label, identifier: element?.identifier, on: settled) }) {
                    return true
                }
                if !last {
                    dynamicTypeFindings.append(what)
                    return true
                }
                cameBack = true
                print("AUDIT [\(name)] \(what) \(frame.map { NSCoder.string(for: $0) } ?? "") \(element.map { "\($0.elementType.rawValue)" } ?? ""): \(issue.detailedDescription) (on the third look)")
                return false
            }
        }
        if explainedAfter > 0 {
            print("AUDIT SNAPSHOT AFTER [\(name)] \(explainedAfter)× explained only by the snapshot taken after the audit")
        }
        if lookAgain > 0, !cameBack {
            print("AUDIT LOOKED AGAIN [\(name)] the Dynamic Type findings didn't come back (look \(lookAgain))")
        }
        if let unreadable, !unreadable.isEmpty {
            print("UNREADABLE [\(name)] " + unreadable.joined(separator: "; "))
        }
        for (why, count) in ignored.sorted(by: { $0.key < $1.key }) {
            print("AUDIT IGNORED [\(name)] \(count)× \(why)")
        }
        for (index, issue) in known.enumerated() {
            guard let hits = knownHits[index] else {
                print("KNOWN ISSUE NOT SEEN [\(name)]: \(issue.name)")
                continue
            }
            print("KNOWN ISSUE [\(name)] \(issue.name): \(hits.count)× " + hits.prefix(4).joined(separator: "; "))
            XCTExpectFailure("Known issue, left for its owner: \(issue.name)") {
                XCTFail("\(name): \(hits.count) audit issues from \(issue.name), such as " + hits.prefix(4).joined(separator: "; "),
                        file: file, line: line)
            }
        }
        // The unnamed hit regions on the iPad table are its column headers; there can't be more of them
        // (none, now that iPad draws its own 44pt header).
        let shortHeaders = screen.tableHeaders.filter { $0.frame.height < 44 }.count
        XCTAssertLessThanOrEqual(unnamedHitRegions, shortHeaders, "\(name): unnamed small hit regions beyond the table's headers", file: file, line: line)
    }

    /// With the keyboard up, waits for it to stop moving (the same frame three looks running, 0.3s apart, six
    /// seconds at most): the audit's own text-size change, with the keyboard still rising or settling under a
    /// busy machine, is when its Dynamic Type findings flaked. Nothing to wait for without a keyboard.
    func waitUntilKeyboardSteady(_ app: XCUIApplication, limit: TimeInterval = 6) {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists else { return }
        let deadline = Date().addingTimeInterval(limit)
        var last = CGRect.zero, steady = 0
        while steady < 3, Date() < deadline {
            let frame = keyboard.exists ? keyboard.frame : .zero
            steady = frame == last ? steady + 1 : 0
            last = frame
            pause(0.3)
        }
    }

    /// Why an audit issue isn't a defect in Starhop, or nil when it is one.
    private func falsePositive(_ issue: XCUIAccessibilityAuditIssue, element: XCUIElement?, frame: CGRect?,
                               on screen: Screen, modal: Bool, checkedAtAX5: Bool, unreadable: [String]?) -> String? {
        let type = issue.auditType
        // Map cards use fixed type that grows with the map's zoom, not Dynamic Type, and a node card's
        // artists fit one line by design; each card's VoiceOver label carries every word, and at
        // accessibility sizes the map opens at zoom 1.25 (docs/design/m0-screens.md: "Dynamic Type to AX5
        // everywhere but map cards").
        if type == .dynamicType || type == .textClipped, let frame, let map = screen.map,
           screen.elements.contains(where: { $0.type == .staticText && $0.isInside(map) && $0.frame.isClose(to: frame) }) {
            return "map card text: fixed by the spec, scaled by zoom"
        }
        if type == .contrast, let element, let frame, isHiddenRoleStat(element, frame: frame, on: screen) {
            return "map card stats at opacity 0: the row of the role the card isn't in, kept for the hop"
        }
        if type == .contrast, let frame, isUnderPanel(frame, on: screen) {
            return "map card text under the sidebar or the inspector, where the map fades out on purpose"
        }
        // WCAG 1.4.3 leaves out a control that's off: Song's No Preview and Apple Music for a song with
        // neither (the demo songs of `-StarhopDemoFiles`).
        if type == .contrast, let element, let frame, isOff(frame, label: element.label, on: screen) {
            return "the words of a control that's off"
        }
        // Navigation bars cap their text's size and offer the Large Content Viewer instead: the Song
        // page's inline title, the iPad map's Show menu.
        if type == .dynamicType, let frame, screen.bars.contains(where: { $0.contains(CGPoint(x: frame.midX, y: frame.midY)) }) {
            return "text in a navigation bar: the bar caps its size (system)"
        }
        // The toolbar's search field is the system's; its placeholder truncates the way the system draws it.
        if type == .textClipped, let frame, element?.elementType == .staticText,
           screen.bars.contains(where: { $0.contains(CGPoint(x: frame.midX, y: frame.midY)) }) {
            return "a title in a navigation bar: it truncates by design, like the bar's own titles, and the iPhone focus picker's button carries the whole title for VoiceOver and the Large Content Viewer"
        }
        if type == .textClipped, element?.elementType == .searchField {
            return "the search field's placeholder (system)"
        }
        // A one-line text field scrolls its text sideways as it's typed; what the audit predicts clipped at
        // larger sizes is its prompt, drawn by the system (Jot's From and Into, "Song or artist").
        if type == .textClipped, element?.elementType == .textField {
            return "a one-line text field's prompt (system)"
        }
        // The keyboard's QuickType bar, the system's own.
        if type == .sufficientElementDescription, issue.detailedDescription.contains("TUIPredictionViewCell") {
            return "the keyboard's QuickType bar (system)"
        }
        // With a sheet or popover up, VoiceOver stays inside it on purpose, so the text visible behind it
        // reads as unreachable; the keyboard's key caps are the system's.
        if type == .elementDetection, element == nil, modal || screen.keyboard != nil {
            return "text behind a sheet or popover, or on the keyboard (by design)"
        }
        // Rows scrolled under the tab bar or the navigation bar show through the system's glass, blurred
        // and refracted, where no element is: the text belongs to the row beneath.
        if type == .elementDetection, element == nil, screen.hasTextUnderBars {
            return "text seen through a bar's glass, from a row scrolled under it"
        }
        // Around an iPad form sheet the window behind is dimmed on purpose; its text has no element the
        // audit can name, and its contrast is the dimming's.
        if type == .contrast, element == nil, modal {
            return "text dimmed behind a sheet (by design)"
        }
        if type == .contrast, let frame, screen.bars.contains(where: { $0.intersects(frame) }) {
            return "contrast of text under or in a bar's glass"
        }
        // A row the keyboard covers (Jot's list under the keys): what's measured there is the keyboard.
        if type == .contrast, let frame, screen.keyboard?.intersects(frame) ?? false {
            return "contrast of text under the keyboard"
        }
        if type == .textClipped, element == nil, checkedAtAX5, screen.table == nil {
            return "clipping predicted on an unnamed element; DynamicTypeTests checks this screen at AX5"
        }
        if type == .hitRegion, element == nil, screen.table != nil {
            return "the table's column headers (system; counted against them below)"
        }
        if type == .contrast {
            return contrastFalsePositive(element: element, frame: frame, on: screen, unreadable: unreadable)
        }
        return nil
    }

    /// The audit's contrast check misreads text on Liquid Glass and on the system's selection pills, so
    /// each element it names is measured again from its own pixels: at least 1% of them (the cores of the
    /// letters) must stand 4.5:1 off the background for the issue to be false.
    private func contrastFalsePositive(element: XCUIElement?, frame: CGRect?, on screen: Screen, unreadable: [String]?) -> String? {
        guard let element, let frame else {
            // The audit doesn't always name the element (the same screen names it on one run and not the
            // next). Every piece of text on screen was measured before the audit: when all of it reads,
            // the issue can't be about text anyone can see.
            if let unreadable, unreadable.isEmpty { return "contrast on an unnamed element; every text on screen measured 4.5:1 or better" }
            // On the iPad table, every contrast issue the audit could name was a cell scrolled out of
            // sight under the header (drawn black in its screenshot) or measured 5.9:1 or better.
            return screen.table != nil ? "contrast on an unnamed table cell (off screen)" : nil
        }
        guard screen.window.intersects(frame), frame.minY >= screen.window.minY else {
            return "contrast on an element off screen"
        }
        guard let image = element.screenshot().image.cgImage, let measured = Contrast.measure(image), measured.share >= 0.01 else {
            return nil
        }
        return "contrast measured again on screen, \(String(format: "%.1f", measured.ratio)):1"
    }

    /// Map card text at or under a panel's edge (iPad): where the map meets the sidebar or the inspector its
    /// cards fade out over 40pt, from nothing at the panel's edge, and nothing shows under the panel
    /// (MapScreen's EdgeFade), so the text there is faded or hidden on purpose. The inspector's content
    /// starts 20pt in from its edge.
    private func isUnderPanel(_ frame: CGRect, on screen: Screen) -> Bool {
        guard let map = screen.map,
              screen.elements.contains(where: { $0.type == .staticText && $0.isInside(map) && $0.frame.isClose(to: frame) })
        else { return false }
        let fade: CGFloat = 40
        if let sidebar = screen.sidebar, frame.minX < sidebar.frame.maxX + fade { return true }
        if let inspector = screen.inspectorMinX, frame.maxX > inspector - 20 - fade { return true }
        return false
    }

    /// A map card holds both roles' key and tempo rows, so a node card morphs into the focus card through a
    /// hop (SongCard): the row of the role it isn't in sits at opacity 0. XCUITest and the audit still list
    /// that row's text inside the card, but VoiceOver reads each card as one element with its own label, so
    /// nobody meets it. True for text in a card that is one of the card's key, tempo or "BPM", and that
    /// isn't drawn: under 1% of its pixels stand 4.5:1 off the background. Titles, artists and every row
    /// that shows are still measured.
    private func isHiddenRoleStat(_ element: XCUIElement, frame: CGRect, on screen: Screen) -> Bool {
        guard let map = screen.map,
              let text = screen.elements.first(where: { $0.type == .staticText && $0.isInside(map) && $0.frame.isClose(to: frame) }),
              let card = text.ancestors.reversed().map({ screen.elements[$0] }).first(where: { $0.type == .button && $0.isInside(map) })
        else { return false }
        // The card's label reads "Title, artists. 10B, D major. 112 BPM. ..." (MapCanvas).
        let label = text.label
        guard label == "BPM" || card.label.contains(". \(label), ") || card.label.contains(". \(label) BPM") else {
            return false
        }
        guard let image = element.screenshot().image.cgImage, let measured = Contrast.measure(image) else { return false }
        return measured.share < 0.01
    }
}

@MainActor
extension StarhopUITestCase {
    /// An element at `frame` labelled `label` is a control that's off, or sits in one.
    private func isOff(_ frame: CGRect, label: String, on screen: Screen) -> Bool {
        screen.elements.contains { element in
            element.label == label && element.frame.isClose(to: frame)
                && (!element.isEnabled || element.ancestors.contains { !screen.elements[$0].isEnabled })
        }
    }

    /// Every piece of the app's text on screen, measured from one screenshot, that doesn't reach 4.5:1:
    /// "'label' ratio:1". Text under or in the system's bars, or under the keyboard, is left out (they
    /// cover what's beneath on purpose). Nil when the screenshot doesn't line up with the window.
    func unreadableText(_ app: XCUIApplication, on screen: Screen) -> [String]? {
        // Drawn upright first: in landscape the screenshot's bitmap is portrait with an orientation flag.
        let shot = app.screenshot().image
        let format = UIGraphicsImageRendererFormat()
        format.scale = shot.scale
        let upright = UIGraphicsImageRenderer(size: shot.size, format: format).image { _ in shot.draw(at: .zero) }
        guard let image = upright.cgImage, screen.window.width > 0 else { return nil }
        let scale = CGFloat(image.width) / screen.window.width
        guard abs(CGFloat(image.height) / screen.window.height - scale) < 0.05 else { return nil }
        var unreadable: [String] = []
        // Not a blank (an empty BPM column's space has nothing to read), and not the words of a control
        // that's off, which WCAG 1.4.3 leaves out (Song's No Preview and Apple Music for a song with neither).
        for text in screen.elements where text.type == .staticText && !text.isSystemChrome
            && !text.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && text.isEnabled && !text.ancestors.contains(where: { !screen.elements[$0].isEnabled }) {
            let frame = text.frame
            guard screen.window.contains(frame), frame.width >= 4, frame.height >= 4,
                  !screen.bars.contains(where: { $0.intersects(frame) }), !(screen.keyboard?.intersects(frame) ?? false),
                  let crop = image.cropping(to: CGRect(x: frame.minX * scale, y: frame.minY * scale,
                                                       width: frame.width * scale, height: frame.height * scale).integral),
                  let measured = Contrast.measure(crop) else { continue }
            if measured.share < 0.01 {
                unreadable.append("'\(text.label)' \(String(format: "%.1f", measured.ratio)):1")
            }
        }
        return unreadable
    }
}

/// WCAG contrast, measured from a picture of an element.
enum Contrast {
    /// The background is the commonest colour; `ratio` is the best contrast any colour covering 3 pixels
    /// or more has against it, and `share` is the part of the picture at 4.5:1 or better.
    static func measure(_ cg: CGImage) -> (ratio: Double, share: Double)? {
        guard cg.width > 0, cg.height > 0 else { return nil }
        let width = cg.width, height = cg.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        var counts: [UInt32: Int] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            counts[UInt32(pixels[i]) << 16 | UInt32(pixels[i + 1]) << 8 | UInt32(pixels[i + 2]), default: 0] += 1
        }
        guard let background = counts.max(by: { $0.value < $1.value })?.key else { return nil }
        let backgroundLuminance = luminance(background)
        var best = 1.0, passing = 0
        for (colour, count) in counts {
            let l = luminance(colour)
            let ratio = (max(l, backgroundLuminance) + 0.05) / (min(l, backgroundLuminance) + 0.05)
            if ratio >= 4.5 { passing += count }
            if count >= 3 { best = max(best, ratio) }
        }
        return (best, Double(passing) / Double(width * height))
    }

    private static func luminance(_ colour: UInt32) -> Double {
        func linear(_ c: UInt32) -> Double {
            let v = Double(c) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(colour >> 16 & 255) + 0.7152 * linear(colour >> 8 & 255) + 0.0722 * linear(colour & 255)
    }
}

extension CGRect {
    func isClose(to other: CGRect, within tolerance: CGFloat = 1) -> Bool {
        abs(minX - other.minX) <= tolerance && abs(minY - other.minY) <= tolerance
            && abs(width - other.width) <= tolerance && abs(height - other.height) <= tolerance
    }
}
