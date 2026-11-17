#if os(iOS)
import UIKit
#endif

/// A tap or tick fired from the action that earns it, through UIKit's generators, on iPhone and iPad; the
/// Mac has none to give. Not `.sensoryFeedback`: tonight it crashed reading a view SwiftUI had already
/// removed (the import's haptic as the focus moved; docs/lessons.md), and these fire as a row goes away (a
/// song added from After, a menu's Add to Set, Save Transition).
@MainActor
enum Haptics {
    static func lightImpact() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    static func selection() {
        #if os(iOS)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }
}
