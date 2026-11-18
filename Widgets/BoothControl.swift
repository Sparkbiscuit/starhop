import AppIntents
import SwiftUI
import WidgetKit

/// Booth in Control Center, on the Lock Screen's bottom corners and on the Action button (iOS), and in
/// Control Center and the menu bar on the Mac: the walk to the booth, phone in hand, one press
/// (docs/design/widgets.md). A tap runs `OpenBoothIntent`, which opens Starhop on Booth. White, the
/// system's own: Jot's control is the gold one.
struct BoothControl: ControlWidget {
    static let kind = "com.christoforakis.starhop.booth"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenBoothIntent()) {
                Label {
                    Text(LocalizedStringResource("booth.title"))
                } icon: {
                    Image(systemName: "headphones")
                }
            }
        }
        .displayName(LocalizedStringResource("booth.title"))
        .description(LocalizedStringResource("booth.intentDescription"))
    }
}
