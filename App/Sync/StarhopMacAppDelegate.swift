#if os(macOS)
import AppKit
import CloudKit

/// The Mac's app delegate, for iCloud sync's pushes only: registers for remote notifications and hands
/// CloudKit's silent pushes to the engine (`SyncModel`). iOS does the same in `StarhopAppDelegate`.
@MainActor
final class StarhopMacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        if SyncModel.shared.syncsOnPro {
            NSApplication.shared.registerForRemoteNotifications()
        }
    }

    func application(_ application: NSApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        // CloudKit reads the token itself; nothing to send anywhere.
    }

    func application(_ application: NSApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        SyncModel.shared.remoteNotificationRegistrationFailed(error)
    }

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        let container = CKNotification(fromRemoteNotificationDictionary: userInfo)?.containerIdentifier
        Task {
            _ = await SyncModel.shared.handleRemoteNotification(containerIdentifier: container)
        }
    }
}
#endif
