#if os(macOS)
import AppKit
import SwiftUI

/// The Mac's About panel, from the app menu (Starhop > About Starhop): the system's panel (icon, name, version
/// and build, which it reads from the app) with credits under it, all at the panel's small size: the plan line
/// About's view has (`AboutPlan`), with See Plans after it, then Give a Friend Two Weeks of Pro while the offer
/// lasts (`GiftOffer`), the three pages as links, the non-affiliation line, and where the acknowledgements are
/// (Settings, under About: 294 song credits don't belong in a panel). The links are `goldText` with no underline,
/// as See Plans is in Settings' About.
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

        // Give a Friend Two Weeks of Pro under the plan, as About's row is, while the offer lasts
        // (docs/design/gift-pro.md): a link like the pages', with no glyph, as theirs have none here. It opens the
        // system's share picker on the offer (`PanelLinkHandler`).
        if GiftOffer.isAvailable() {
            line(String(localized: .giftTitle), extra: link(giftURL))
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

    /// Give a Friend Two Weeks of Pro's link in the credits: only a marker for `PanelLinkHandler`, which shares the
    /// offer instead of opening it. Handed to the app as a URL it's no `StarhopLink`, so nothing happens.
    static let giftURL = URL(string: "starhop://gift")!

    /// The links take the colour their words carry (`goldText`) with no underline, rather than the panel's link
    /// colour and underline; See Plans opens the plans sheet in the window in front, and Give a Friend Two Weeks
    /// of Pro the share picker. If the panel's text view isn't found (a later macOS), the links keep the panel's
    /// look, See Plans goes through its `starhop://plans` URL instead, and the gift's link does nothing.
    private static func styleLinks() {
        guard let textView = creditsView() else { return }
        var attributes = textView.linkTextAttributes ?? [:]
        attributes[.foregroundColor] = nil
        attributes[.underlineStyle] = 0
        textView.linkTextAttributes = attributes
        if textView.delegate == nil { textView.delegate = PanelLinkHandler.shared }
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

/// The About panel's own links. See Plans: the plans sheet comes up in the window in front (`LinkRequests`), and
/// the panel steps aside so the sheet isn't under it. Give a Friend Two Weeks of Pro: the system's share picker,
/// under its words, with what About's row shares (`GiftShareLink`): the offer's words and link, previewed as
/// "Two Weeks of Starhop Pro" beside the app's icon. The pages' links go on to the browser as before.
@MainActor
private final class PanelLinkHandler: NSObject, NSTextViewDelegate {
    static let shared = PanelLinkHandler()

    /// The picker while it's up.
    private var picker: NSSharingServicePicker?

    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let url = link as? URL ?? (link as? String).flatMap(URL.init(string:))
        guard let url else { return false }
        if url == AboutPanel.giftURL {
            shareGift(from: textView, at: charIndex)
            return true
        }
        guard StarhopLink(url: url) == .plans else { return false }
        textView.window?.orderOut(nil)
        LinkRequests.shared.request(.plans)
        return true
    }

    private func shareGift(from textView: NSTextView, at charIndex: Int) {
        let link = NSPreviewRepresentingActivityItem(
            item: GiftOffer.link as NSURL,
            title: String(localized: .giftPreview),
            image: nil,
            icon: NSImage(resource: .aboutIcon)
        )
        let picker = NSSharingServicePicker(items: [String(localized: .giftMessage), link])
        self.picker = picker
        picker.show(relativeTo: linkRect(in: textView, at: charIndex), of: textView, preferredEdge: .minY)
    }

    /// Where the clicked link's words are in the text view, for the picker to point at: its first line's rect,
    /// or the whole view if it can't be found.
    private func linkRect(in textView: NSTextView, at charIndex: Int) -> NSRect {
        guard let storage = textView.textStorage, let window = textView.window, charIndex < storage.length else {
            return textView.bounds
        }
        var range = NSRange()
        _ = storage.attribute(.link, at: charIndex, effectiveRange: &range)
        let onScreen = textView.firstRect(forCharacterRange: range, actualRange: nil)
        guard onScreen.width > 0 else { return textView.bounds }
        return textView.convert(window.convertFromScreen(onScreen), from: nil)
    }
}
#endif
