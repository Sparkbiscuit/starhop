#if os(macOS)
import AppKit
import SwiftUI

/// The Mac's About panel, from the app menu (Starhop > About Starhop): the system's panel (icon, name, version
/// and build, which it reads from the app) with credits under it: the three pages as links, the non-affiliation
/// line, and where the acknowledgements are (Settings, under About: 294 song credits don't belong in a panel).
struct AboutCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button {
                AboutPanel.show()
            } label: {
                Text(.aboutTitle)
            }
        }
    }
}

@MainActor
enum AboutPanel {
    static func show() {
        NSApplication.shared.orderFrontStandardAboutPanel(options: [.credits: credits()])
        NSApplication.shared.activate()
    }

    /// The credits: centred, small, in the system's text colours so the panel's own appearance decides them.
    static func credits() -> NSAttributedString {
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

        // The three pages on one line, each a link.
        let pages: [(LocalizedStringResource, URL)] = [
            (.aboutSupport, AboutLinks.support), (.aboutPrivacy, AboutLinks.privacy), (.aboutTerms, AboutLinks.terms),
        ]
        for (index, page) in pages.enumerated() {
            line(String(localized: page.0), extra: [.link: page.1], end: "")
            if index < pages.count - 1 { line(" · ", end: "") }
        }
        line("")
        line(String(localized: .aboutNotAffiliated))
        line(String(localized: .aboutPanelSettings), end: "")
        return out
    }
}
#endif
