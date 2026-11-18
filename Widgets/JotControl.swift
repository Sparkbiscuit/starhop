import AppIntents
import SwiftUI
import WidgetKit

/// Jot a Transition in Control Center, on the Lock Screen's bottom corners and on the Action button (iOS),
/// and in Control Center and the menu bar on the Mac. A tap runs `JotTransitionIntent`, which opens Starhop
/// on Jot: the same intent Siri and Shortcuts run, compiled into the app and this extension both, as Apple
/// asks of a control that opens its app.
struct JotControl: ControlWidget {
    static let kind = "com.christoforakis.starhop.jot"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: JotTransitionIntent()) {
                Label {
                    Text(LocalizedStringResource("jot.title"))
                } icon: {
                    Image(systemName: "square.and.pencil")
                }
            }
            // Star gold: Jot is the primary action, and gold means the primary action (art-bar.md, rule 5).
            .tint(.starGold)
        }
        .displayName(LocalizedStringResource("jot.title"))
        .description(LocalizedStringResource("jot.intentDescription"))
    }
}
