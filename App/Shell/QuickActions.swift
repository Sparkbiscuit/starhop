#if os(iOS)
import SwiftUI
import UIKit

/// The Home Screen quick actions: Jot a Transition (docs/design/navigation.md, Capture outside the app): long
/// press the icon, tap, type; Booth; and Listen, Jot with From already listening (docs/design/listen.md). It's registered at launch as a dynamic item, so its title comes from the string
/// catalog. A tap that launches the app or brings it back lands here, and the first window to look opens Jot.
@MainActor @Observable
final class QuickActions {
    static let shared = QuickActions()
    static let jotType = "com.christoforakis.starhop.jot"
    static let boothType = "com.christoforakis.starhop.booth"
    static let listenType = "com.christoforakis.starhop.listen"

    static func register() {
        UIApplication.shared.shortcutItems = [
            UIApplicationShortcutItem(
                type: jotType, localizedTitle: String(localized: .jotTitle), localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "square.and.pencil")
            ),
            UIApplicationShortcutItem(
                type: boothType, localizedTitle: String(localized: .boothTitle), localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "headphones")
            ),
            UIApplicationShortcutItem(
                type: listenType, localizedTitle: String(localized: .listenButton), localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "shazam.logo")
            ),
        ]
    }

    @discardableResult
    func handle(_ item: UIApplicationShortcutItem) -> Bool {
        if item.type == Self.boothType {
            BoothRequests.shared.request()
            return true
        }
        if item.type == Self.listenType {
            JotRequests.shared.request(listening: true)
            return true
        }
        guard item.type == Self.jotType else { return false }
        JotRequests.shared.request()
        return true
    }
}

/// Only here for the quick action: SwiftUI still makes and runs the window.
final class StarhopSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let item = connectionOptions.shortcutItem { QuickActions.shared.handle(item) }
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem) async -> Bool {
        QuickActions.shared.handle(shortcutItem)
    }
}
#endif
