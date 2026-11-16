import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// The app's motions (docs/design/m0-screens.md, Motion). With Reduce Motion every one is a 0.2s fade:
/// callers that move things should also swap their transition for `.opacity` then.
enum Motion: Sendable, CaseIterable {
    /// A new song takes the map's focus.
    case refocus
    /// Lines tracing in after a hop, 50ms later per step (`drawOn(step:reduceMotion:)`).
    case drawOn
    /// The sky taking the focus song's colour.
    case wash
    /// A control under a finger or click (`pressScale`).
    case press
    /// Everything else that changes on screen.
    case standard

    /// How far a pressed control shrinks.
    static let pressScale: CGFloat = 0.97
    /// The gap between one draw-on step and the next.
    static let drawOnStagger: Double = 0.05

    func animation(reduceMotion: Bool) -> Animation {
        if reduceMotion { return .easeInOut(duration: 0.2) }
        switch self {
        case .refocus: return .spring(duration: 0.5, bounce: 0.12)
        case .drawOn: return .easeOut(duration: 0.35)
        case .wash: return .easeInOut(duration: 0.6)
        case .press: return .snappy(duration: 0.2)
        case .standard: return .smooth(duration: 0.25)
        }
    }

    /// `drawOn` for step `step` (0 is the first), starting 50ms after the step before.
    static func drawOn(step: Int, reduceMotion: Bool) -> Animation {
        let base = Motion.drawOn.animation(reduceMotion: reduceMotion)
        return reduceMotion ? base : base.delay(Double(max(step, 0)) * drawOnStagger)
    }

    /// The system's Reduce Motion setting now, for code outside a view, such as a model's `withAnimation`.
    /// Views read `\.accessibilityReduceMotion` instead.
    @MainActor static var systemReduceMotion: Bool {
        #if os(iOS)
        UIAccessibility.isReduceMotionEnabled
        #else
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #endif
    }

    /// This motion under the system's current setting.
    @MainActor var current: Animation {
        animation(reduceMotion: Self.systemReduceMotion)
    }
}

extension View {
    /// `.animation(_:value:)` with one of the app's motions, honouring Reduce Motion.
    func animation(_ motion: Motion, value: some Equatable) -> some View {
        modifier(MotionAnimation(motion: motion, value: value))
    }
}

private struct MotionAnimation<Value: Equatable>: ViewModifier {
    let motion: Motion
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(motion.animation(reduceMotion: reduceMotion), value: value)
    }
}

/// A plain button that shrinks to 97% while pressed (`Motion.press`).
struct PressableButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? Motion.pressScale : 1)
            .animation(Motion.press.animation(reduceMotion: reduceMotion), value: configuration.isPressed)
    }
}
