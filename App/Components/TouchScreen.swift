import SwiftUI
#if os(macOS)
import AppKit
#endif

extension EnvironmentValues {
    /// The window is on a screen you can touch: always on iPhone and iPad; on the Mac, a touchscreen MacBook
    /// (macOS 27, `NSScreen.touchCapabilities`), read from the window's own screen and kept up as the window
    /// moves between screens (`TouchScreenWatch`). Where it's true a finger has to be able to do everything:
    /// targets are 44pt, and nothing waits for a hover to show itself (art bar, Functional and rule 13).
    @Entry var isTouchScreen: Bool = {
        #if os(macOS)
        false
        #else
        true
        #endif
    }()
}

#if os(macOS)
/// Sets `isTouchScreen` for a window's content from the screen the window is on. A window dragged from a
/// touchscreen MacBook to an external display (or back) changes with it.
struct TouchScreenWatch: ViewModifier {
    @State private var isTouchScreen = false

    func body(content: Content) -> some View {
        content
            .environment(\.isTouchScreen, isTouchScreen)
            .background {
                TouchScreenReader(isTouchScreen: $isTouchScreen)
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
    }
}

/// Reads whether its window's screen takes touch, when it joins a window and whenever the window changes
/// screens.
private struct TouchScreenReader: NSViewRepresentable {
    @Binding var isTouchScreen: Bool

    func makeNSView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.onChange = { value in
            // Out of the view update that moved the window.
            Task { @MainActor in
                if isTouchScreen != value { isTouchScreen = value }
            }
        }
        return view
    }

    func updateNSView(_ view: ReaderView, context: Context) {}

    final class ReaderView: NSView {
        var onChange: ((Bool) -> Void)?
        private var observer: NSObjectProtocol?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            // Leaving a window (it closed) lets the old one's notifications go.
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            guard let window else { return }
            observer = NotificationCenter.default.addObserver(
                forName: NSWindow.didChangeScreenNotification, object: window, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.report() }
            }
            report()
        }

        private func report() {
            onChange?(Self.takesTouch(window?.screen))
        }

        static func takesTouch(_ screen: NSScreen?) -> Bool {
            #if DEBUG
            // `-StarhopTouchScreen YES` (Debug): act as if on a touchscreen MacBook, for the shots and the
            // tests, on a Mac that has none.
            if DebugFlags.bool("StarhopTouchScreen") { return true }
            #endif
            guard let screen else { return false }
            if #available(macOS 27, *) {
                return screen.touchCapabilities.contains(.multiTouch)
            }
            return false
        }
    }
}
#endif
