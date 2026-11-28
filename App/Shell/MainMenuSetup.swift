#if os(iOS)
import CloudKit
import SwiftUI
import UIKit

/// Open Backup… (⌘O) and Find… (⌘F) on iPad and iPhone with a keyboard (docs/design/m0-screens.md,
/// Keyboard and menus).
///
/// iPadOS 26 starts the menu bar with UIKit's own File > Open... (⌘O, there because the app opens JSON
/// handed over from other apps) and Edit > Find (⌘F, Find Next, and the rest). Nothing in the app answers
/// either, and the menu builder throws out any later command with the same shortcut ("Replacement elements
/// conflict with existing elements"), so StarhopCommands' two never reached the app, and in the search
/// field ⌘O typed an "o". SwiftUI pins those groups with a configuration of its own, so
/// `UIMainMenuSystem`'s public one is ignored, and no `CommandGroupPlacement` lands on either group.
///
/// UIKit hands the app delegate the menu after SwiftUI has put its commands in, so this one swaps UIKit's
/// two groups for Open Backup… and Find…, in the same places, and sends each to the key window's models.
/// The Mac's menu is AppKit's: StarhopCommands has these two there.
///
/// **Delete (⌫)** (docs/design/m1-screens.md, Keyboard and menus): StarhopCommands puts its own Delete,
/// with ⌫, in the Edit menu on iPad, since SwiftUI maps the backspace key. UIKit's Edit menu has a Delete
/// of its own (`delete:`), which would list a second "Delete"; when UIKit's holds no key, this takes it out.
/// If it ever holds ⌫ itself, the builder throws out StarhopCommands' as a duplicate, so UIKit's stays and
/// its `delete:` comes here, at the end of the responder chain, and does the same thing. A text field
/// earlier in the chain still deletes its own selection. (Not yet seen on a device or simulator: watch the
/// MenuBuilder log, docs/lessons.md.)
///
/// It also registers for remote notifications and hands CloudKit's silent pushes to iCloud sync
/// (`SyncModel`); the Mac's are `StarhopMacAppDelegate`'s.
@MainActor
final class StarhopAppDelegate: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        QuickActions.register()
        // iCloud sync hears the other device's changes through CloudKit's silent pushes (SyncModel).
        if SyncModel.shared.syncsOnPro {
            application.registerForRemoteNotifications()
        }
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        // CloudKit reads the token itself; nothing to send anywhere.
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        SyncModel.shared.remoteNotificationRegistrationFailed(error)
    }

    /// A silent push: CloudKit's, for the other device's changes, goes to the sync engine.
    func application(
        _ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any]
    ) async -> UIBackgroundFetchResult {
        let container = CKNotification(fromRemoteNotificationDictionary: userInfo)?.containerIdentifier
        return await SyncModel.shared.handleRemoteNotification(containerIdentifier: container) ? .newData : .noData
    }

    /// The scene delegate that hears the Home Screen quick action (`QuickActions`).
    func application(
        _ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        if connectingSceneSession.role == .windowApplication {
            configuration.delegateClass = StarhopSceneDelegate.self
        }
        return configuration
    }

    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .main else { return }
        let openBackup = UIKeyCommand(
            title: String(localized: .commandImportFile), action: #selector(openBackup(_:)),
            input: "o", modifierFlags: .command
        )
        let find = UIKeyCommand(
            title: String(localized: .commandFind), action: #selector(findInWindow(_:)),
            input: "f", modifierFlags: .command
        )
        place(openBackup, replacing: .open, orAtStartOf: .file, in: builder)
        place(find, replacing: .find, orAtStartOf: .edit, in: builder)

        let systemDelete = #selector(UIResponderStandardEditActions.delete(_:))
        if let command = builder.command(for: systemDelete), (command as? UIKeyCommand)?.input == nil {
            builder.remove(command: systemDelete)
        }
    }

    @objc func openBackup(_ sender: Any?) {
        MenuCommandTarget.inKeyWindow?.openBackup()
    }

    @objc func findInWindow(_ sender: Any?) {
        MenuCommandTarget.inKeyWindow?.find()
    }

    /// UIKit's Delete, should it stay in the menu: the key window's selected set song or idea.
    override func delete(_ sender: Any?) {
        MenuCommandTarget.inKeyWindow?.delete()
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(delete(_:)) {
            return MenuCommandTarget.inKeyWindow?.canDelete() ?? false
        }
        return super.canPerformAction(action, withSender: sender)
    }

    private func place(_ command: UIKeyCommand, replacing group: UIMenu.Identifier, orAtStartOf menu: UIMenu.Identifier, in builder: any UIMenuBuilder) {
        let inline = UIMenu(options: .displayInline, children: [command])
        if builder.menu(for: group) != nil {
            builder.replace(menu: group, with: inline)
        } else {
            builder.insertChild(inline, atStartOfMenu: menu)
        }
    }
}

/// Where the menu's Open Backup…, Find… and UIKit's Delete go: each window puts one of these behind its
/// content, and the app delegate picks the key window's.
final class MenuCommandTarget: UIView {
    var openBackup: () -> Void = {}
    var find: () -> Void = {}
    var canDelete: () -> Bool = { false }
    var delete: () -> Void = {}

    private static let all = NSHashTable<MenuCommandTarget>.weakObjects()

    static var inKeyWindow: MenuCommandTarget? {
        all.allObjects.first { $0.window?.isKeyWindow == true }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        Self.all.add(self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

/// A window's `MenuCommandTarget`, kept pointing at its models.
struct MenuCommandTargetView: UIViewRepresentable {
    var openBackup: () -> Void
    var find: () -> Void
    var canDelete: () -> Bool
    var delete: () -> Void

    func makeUIView(context: Context) -> MenuCommandTarget {
        MenuCommandTarget()
    }

    func updateUIView(_ target: MenuCommandTarget, context: Context) {
        target.openBackup = openBackup
        target.find = find
        target.canDelete = canDelete
        target.delete = delete
    }
}
#endif
