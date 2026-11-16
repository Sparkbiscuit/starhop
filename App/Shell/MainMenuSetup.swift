#if os(iOS)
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
@MainActor
final class StarhopAppDelegate: UIResponder, UIApplicationDelegate {
    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        guard builder.system == .main else { return }
        let openBackup = UIKeyCommand(
            title: String(localized: .commandOpenBackup), action: #selector(openBackup(_:)),
            input: "o", modifierFlags: .command
        )
        let find = UIKeyCommand(
            title: String(localized: .commandFind), action: #selector(findInWindow(_:)),
            input: "f", modifierFlags: .command
        )
        place(openBackup, replacing: .open, orAtStartOf: .file, in: builder)
        place(find, replacing: .find, orAtStartOf: .edit, in: builder)
    }

    @objc func openBackup(_ sender: Any?) {
        MenuCommandTarget.inKeyWindow?.openBackup()
    }

    @objc func findInWindow(_ sender: Any?) {
        MenuCommandTarget.inKeyWindow?.find()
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

/// Where the menu's Open Backup… and Find… go: each window puts one of these behind its content, and the
/// app delegate picks the key window's.
final class MenuCommandTarget: UIView {
    var openBackup: () -> Void = {}
    var find: () -> Void = {}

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

    func makeUIView(context: Context) -> MenuCommandTarget {
        MenuCommandTarget()
    }

    func updateUIView(_ target: MenuCommandTarget, context: Context) {
        target.openBackup = openBackup
        target.find = find
    }
}
#endif
