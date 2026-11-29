#if os(macOS)
import AppKit
import SwiftUI

/// The Mac's About panel, from the app menu (Starhop > About Starhop): the system's panel (icon, name, version
/// and build, which it reads from the app) with credits under it, all at the panel's small size: the plan line
/// About's view has (`AboutPlan`), with See Plans after it, then the three pages as links, the non-affiliation
/// line, and where the acknowledgements are (Settings, under About: 294 song credits don't belong in a panel).
/// The four links are `goldText` with no underline, as See Plans is in Settings' About.
struct AboutCommands: Commands {
    let pro: ProStore
    let library: LibraryModel

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button {
                AboutPanel.show(pro: pro, library: library)
            } label: {
                Text(.aboutTitle)
            }
        }
    }
}

@MainActor
enum AboutPanel {
    static func show(pro: ProStore, library: LibraryModel) {
        let plan = AboutPlan.line(pro: pro, transitions: library.transitions.count)
        NSApplication.shared.orderFrontStandardAboutPanel(options: [.credits: credits(plan: plan)])
        NSApplication.shared.activate()
        styleLinks()
    }

    /// The panel, once it's been shown: the visible panel whose credits are ours. The debug harness shoots it
    /// (`-StarhopAboutPanel`).
    static var window: NSWindow? {
        creditsView()?.window
    }

    /// The credits: centred, in the system's text colours so the panel's own appearance decides them, and the
    /// links in `goldText`. The plan line first, at the legal lines' size, with room after it.
    static func credits(plan: (words: String, seesPlans: Bool)) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.paragraphSpacing = 6
        let plain: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: paragraph,
        ]
        let out = NSMutableAttributedString()

        func line(_ text: String, extra: [NSAttributedString.Key: Any] = [:], end: String = "\n") {
            out.append(NSAttributedString(string: text + end, attributes: plain.merging(extra) { $1 }))
        }

        // The plan, under the version the panel shows above, with room after it before the fine print.
        let planParagraph = NSMutableParagraphStyle()
        planParagraph.alignment = .center
        planParagraph.paragraphSpacing = 12
        let planFont: [NSAttributedString.Key: Any] = [.paragraphStyle: planParagraph]
        if plan.seesPlans {
            line(plan.words + " ", extra: planFont, end: "")
            line(String(localized: .plansSee), extra: planFont.merging(link(StarhopLink.plans.url)) { $1 }.merging([
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize, weight: .semibold),
            ]) { $1 })
        } else {
            line(plan.words, extra: planFont)
        }

        // The three pages on one line, each a link.
        let pages: [(LocalizedStringResource, URL)] = [
            (.aboutSupport, AboutLinks.support), (.aboutPrivacy, AboutLinks.privacy), (.aboutTerms, AboutLinks.terms),
        ]
        for (index, page) in pages.enumerated() {
            line(String(localized: page.0), extra: link(page.1), end: "")
            if index < pages.count - 1 { line(" · ", end: "") }
        }
        line("")
        line(String(localized: .aboutNotAffiliated))
        line(String(localized: .aboutPanelSettings), end: "")
        return out
    }

    /// A link in the credits: `goldText`, with no underline.
    private static func link(_ url: URL) -> [NSAttributedString.Key: Any] {
        [.link: url, .foregroundColor: NSColor(Color.goldText), .underlineStyle: 0]
    }

    /// The links take the colour their words carry (`goldText`) with no underline, rather than the panel's link
    /// colour and underline, and See Plans opens the plans sheet in the window in front. If the panel's text view
    /// isn't found (a later macOS), the links keep the panel's look, and See Plans goes through its
    /// `starhop://plans` URL instead.
    private static func styleLinks() {
        guard let textView = creditsView() else { return }
        var attributes = textView.linkTextAttributes ?? [:]
        attributes[.foregroundColor] = nil
        attributes[.underlineStyle] = 0
        textView.linkTextAttributes = attributes
        if textView.delegate == nil { textView.delegate = PlansLinkHandler.shared }
    }

    /// The panel's credits: the text view showing the non-affiliation line, in a visible panel.
    private static func creditsView() -> NSTextView? {
        let marker = String(localized: .aboutNotAffiliated)
        for window in NSApp.windows where window is NSPanel && window.isVisible {
            if let view = window.contentView.flatMap({ textView(in: $0, containing: marker) }) { return view }
        }
        return nil
    }

    private static func textView(in view: NSView, containing marker: String) -> NSTextView? {
        if let text = view as? NSTextView, text.string.contains(marker) { return text }
        for subview in view.subviews {
            if let found = textView(in: subview, containing: marker) { return found }
        }
        return nil
    }
}

/// See Plans in the About panel: the plans sheet comes up in the window in front (`LinkRequests`), and the
/// panel steps aside so the sheet isn't under it. The pages' links go on to the browser as before.
@MainActor
private final class PlansLinkHandler: NSObject, NSTextViewDelegate {
    static let shared = PlansLinkHandler()

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let url = link as? URL ?? (link as? String).flatMap(URL.init(string:))
        guard let url, StarhopLink(url: url) == .plans else { return false }
        textView.window?.orderOut(nil)
        LinkRequests.shared.request(.plans)
        return true
    }
}
#endif
