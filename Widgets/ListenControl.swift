#if os(iOS)
import AppIntents
import SwiftUI
import WidgetKit

/// Listen in Control Center, on the Lock Screen's bottom corners and on the Action button, on iPhone and
/// iPad (docs/design/listen.md): at a party, phone out, one press, and Jot opens already listening. A tap
/// runs `OpenListenIntent`. `shazam.logo` in white, the system's own: Jot's control is the gold one.
struct ListenControl: ControlWidget {
    static let kind = "com.christoforakis.starhop.listen"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenListenIntent()) {
                Label {
                    Text(LocalizedStringResource("listen.control"))
                } icon: {
                    Image(systemName: "shazam.logo")
                }
            }
        }
        .displayName(LocalizedStringResource("listen.control"))
        .description(LocalizedStringResource("listen.control.description"))
    }
}
#endif
