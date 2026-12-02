import Observation
import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The cap and the map's gold hop share this progress. The chart itself has no dependency on it.
@MainActor @Observable
final class BoothFaderMotion {
    var progress: Double = 0
    var isSnapped = false
}

/// Mixed In as a crossfader (docs/design/booth.md, v3.1). The finger moves a latch, and the cap's spring
/// draws the result. Releasing at the far end logs the mix and sends the cap home under the new key.
struct BoothCrossfader: View {
    struct Pick: Equatable {
        let nightID: String
        let now: BoothNight.Played?
        let next: BoothNight.UpNext
    }

    let from: MusicalKey?
    let to: MusicalKey?
    let pick: Pick?
    let metrics: BoothMetrics
    let motion: BoothFaderMotion
    let mixIn: (Pick) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState private var touching = false
    @State private var dragPick: Pick?
    @State private var latch = BoothFader.home
    @State private var snappedAt: ContinuousClock.Instant?
    @State private var commit: Task<Void, Never>?

    private let spring = Animation.spring(response: 0.26, dampingFraction: 0.5)
    private let fade = Animation.easeInOut(duration: 0.2)

    private var trackY: CGFloat { metrics.faderTrackY }

    var body: some View {
        GeometryReader { proxy in
            // The outer field already has 8pt of margin. On a narrow column keep the keys clear of the cap.
            let inset = min(CGFloat(64), proxy.size.width / 4)
            let span = max(1, proxy.size.width - 2 * inset)
            let keyX = min(CGFloat(22), max(12, (inset - 16) / 2))
            let keySize = min(metrics.faderKey, max(10, (inset - 19) / 1.9))
            ZStack(alignment: .topLeading) {
                BoothFaderTrack(span: span, enabled: pick != nil, highContrast: metrics.increasedContrast)
                    .position(x: inset + span / 2, y: trackY)
                ZStack(alignment: .topLeading) {
                    BoothKeyCode(key: from, size: keySize)
                        .position(x: keyX, y: trackY)
                    if pick != nil, to != nil {
                        BoothKeyCode(key: to, size: keySize)
                            .anchorPreference(key: BoothFaderKeyBounds.self, value: .bounds) { $0 }
                            .position(x: proxy.size.width - keyX, y: trackY)
                    }
                    legend
                        .position(x: proxy.size.width / 2, y: trackY + metrics.faderLegendOffset)
                }
                .backgroundPreferenceValue(BoothFaderKeyBounds.self) { bounds in
                    GeometryReader { keyGeometry in
                        let limit = bounds.map {
                            let keyEdge = proxy.size.width - keyX - keyGeometry[$0].width / 2
                            return keyEdge - inset - BoothFaderCap.width / 2 - 8
                        }
                        BoothFaderCapLayer(motion: motion, span: span, enabled: pick != nil, trailingLimit: limit)
                            .position(x: inset + span / 2, y: trackY)
                    }
                }
            }
            .accessibilityHidden(true)
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(.clear)
                    .frame(width: span + 44, height: 44)
                    .contentShape(Rectangle())
                    .gesture(drag(span: span))
                    .allowsHitTesting(pick != nil && commit == nil)
                    .padding(.top, trackY - 22)
                    .accessibilityHidden(true)
            }
            .overlay {
                #if os(iOS)
                BoothFaderAccessibility(enabled: pick != nil && commit == nil, action: activate)
                    .accessibilitySortPriority(10)
                    .background {
                        // A hardware keyboard's Command-Return, as in 1.0 (VoiceOver uses the element above).
                        Button(action: activate) { Color.clear }
                            .buttonStyle(.plain)
                            .allowsHitTesting(false)
                            .disabled(pick == nil || commit != nil)
                            .keyboardShortcut(.return, modifiers: .command)
                            .accessibilityHidden(true)
                    }
                #else
                Button(action: activate) { Color.clear }
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
                    .disabled(pick == nil || commit != nil)
                    .keyboardShortcut(.return, modifiers: .command)
                    .accessibilityLabel(Text(.boothMixedIn))
                    .accessibilityAction(named: .boothMixedIn, activate)
                    .accessibilityRespondsToUserInteraction(pick != nil)
                    .accessibilitySortPriority(10)
                    .accessibilityIdentifier("booth.mixedIn")
                #endif
            }
        }
        .frame(height: metrics.faderHeight)
        #if DEBUG
        // Start the real spring so the cap hits the stop on the drop, where Mixed In confirms (video.md). The
        // spring (response 0.26, damping 0.5) first reaches the end about 0.10 s in and peaks about 0.15 s in;
        // Reduce Motion's crossfade takes 0.18 s.
        .takeDirector(.crossfader, ready: pick != nil, faderTravel: reduceMotion ? 0.18 : 0.15) { action, _ in
            guard let pick, commit == nil else { return }
            switch action {
            case .command(.prepareFader):
                snap(to: .mixed)
            case .command(.mixedIn):
                mixIn(pick)
                reset()
            default:
                break
            }
        }
        #endif
        .onChange(of: touching) { _, active in
            // A system cancellation doesn't send onEnded.
            if !active {
                dragPick = nil
                if commit == nil { reset() }
            }
        }
        .onChange(of: pick) {
            commit?.cancel()
            commit = nil
            reset()
        }
        .onDisappear {
            commit?.cancel()
            commit = nil
            dragPick = nil
            latch = .home
            snappedAt = nil
            motion.progress = 0
            motion.isSnapped = false
        }
    }

    private var legend: some View {
        Text(.boothMixedIn)
            .font(.booth(metrics.faderLegendSize, weight: .semibold))
            .foregroundStyle(pick == nil ? metrics.labelColor.opacity(0.5) : motion.isSnapped ? Color.starGold : Color.boothInk2)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
    }

    private func drag(span: Double) -> some Gesture {
        DragGesture(minimumDistance: 6)
            .updating($touching) { _, touching, _ in touching = true }
            .onChanged { value in
                guard let pick, commit == nil else { return }
                if dragPick == nil { dragPick = pick }
                guard dragPick == pick else { return }
                let position = BoothFader.dragPosition(travel: value.translation.width, span: span)
                if !snap(to: latch.snapped(at: position)), latch == .home, !reduceMotion, snappedAt == nil {
                    // Follow the finger before the first snap. After a reverse snap the cap stays home
                    // until the latch is crossed again.
                    motion.progress = position
                }
            }
            .onEnded { value in
                guard let pick, dragPick == pick, commit == nil else { return }
                let position = BoothFader.dragPosition(travel: value.translation.width, span: span)
                let projected = BoothFader.dragPosition(travel: value.predictedEndTranslation.width, span: span)
                snap(to: latch.snapped(at: position))
                if latch.completes(at: position, projected: projected) {
                    snap(to: .mixed)
                    finish(pick, at: (snappedAt ?? .now) + .milliseconds(reduceMotion ? 180 : 260))
                } else {
                    reset()
                }
            }
    }

    @discardableResult
    private func snap(to next: BoothFader) -> Bool {
        guard latch != next else { return false }
        latch = next
        snappedAt = .now
        Haptics.selection()
        withAnimation(reduceMotion ? fade : spring) {
            motion.isSnapped = next == .mixed
            motion.progress = next == .mixed ? 1 : 0
        }
        return true
    }

    /// The accessibility action and the keyboard go straight to the same confirmation as a released cap.
    private func activate() {
        guard let pick, commit == nil else { return }
        latch = .mixed
        withAnimation(reduceMotion ? fade : .easeOut(duration: 0.3)) {
            motion.isSnapped = true
            motion.progress = 1
        }
        finish(pick, at: .now + .milliseconds(reduceMotion ? 180 : 300))
    }

    private func finish(_ pick: Pick, at deadline: ContinuousClock.Instant) {
        commit = Task { @MainActor in
            try? await Task.sleep(until: deadline, clock: .continuous)
            guard !Task.isCancelled else { return }
            mixIn(pick)
            commit = nil
            reset()
        }
    }

    private func reset() {
        latch = .home
        snappedAt = nil
        withAnimation(reduceMotion ? fade : spring) {
            motion.progress = 0
            motion.isSnapped = false
        }
    }
}

/// The track and its four mixer ticks (docs/design/booth.md, v3.1).
private struct BoothFaderTrack: View {
    let span: CGFloat
    let enabled: Bool
    let highContrast: Bool

    var body: some View {
        let ink = highContrast ? Color.boothInk2 : Color.ink3
        Path { path in
            path.move(to: CGPoint(x: 0, y: 22))
            path.addLine(to: CGPoint(x: span, y: 22))
        }
        .stroke(ink.opacity(0.55), lineWidth: 1.5)
        .overlay {
            Path { path in
                for fraction in [0.0, 0.25, 0.75, 1.0] {
                    let x = span * fraction
                    path.move(to: CGPoint(x: x, y: 34))
                    path.addLine(to: CGPoint(x: x, y: 39))
                }
            }
            .stroke(ink.opacity(0.45), lineWidth: 1)
        }
        .opacity(enabled ? 1 : 0.45)
        .frame(width: span, height: 44)
    }
}

private struct BoothFaderKeyBounds: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

/// Draws only the moving cap and its gold trail (docs/design/booth.md, v3.1).
private struct BoothFaderCapLayer: View {
    let motion: BoothFaderMotion
    let span: CGFloat
    let enabled: Bool
    let trailingLimit: CGFloat?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            ZStack {
                BoothFaderCap(progress: 0, span: span, enabled: enabled, trailingLimit: nil)
                    .opacity(1 - motion.progress)
                BoothFaderCap(progress: 1, span: span, enabled: enabled, trailingLimit: nil)
                    .opacity(motion.progress)
            }
        } else {
            BoothFaderCap(progress: motion.progress, span: span, enabled: enabled, trailingLimit: trailingLimit)
        }
    }
}

private struct BoothFaderCap: View, Animatable {
    static let width: CGFloat = 30

    var progress: Double
    let span: CGFloat
    let enabled: Bool
    let trailingLimit: CGFloat?

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        // Apply the key's clearance to each drawn frame, after the spring's rubber-band curve.
        let rubberBanded = span * BoothFader.capPosition(progress)
        let x = min(rubberBanded, trailingLimit ?? rubberBanded)
        ZStack(alignment: .leading) {
            if enabled, progress > 0 {
                Path { path in
                    path.move(to: CGPoint(x: 0, y: 22))
                    path.addLine(to: CGPoint(x: x, y: 22))
                }
                .stroke(Color.starGold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.boothInk.opacity(enabled ? 0.94 : 0.35))
                .frame(width: Self.width, height: 42)
                .overlay {
                    Rectangle().fill(Color.boothBlack.opacity(0.75)).frame(width: 2, height: 22)
                }
                .position(x: x, y: 22)
        }
        .frame(width: span, height: 44)
    }
}

#if os(iOS)
/// A plain Mixed In action for VoiceOver, Voice Control and Switch Control (docs/design/booth.md, v3.1).
/// Its default activation runs the same action as the rotor. Touches go through to the drag surface.
private struct BoothFaderAccessibility: UIViewRepresentable {
    let enabled: Bool
    let action: () -> Void

    func makeUIView(context: Context) -> Target {
        Target(frame: .zero)
    }

    func updateUIView(_ view: Target, context: Context) {
        let name = String(localized: .boothMixedIn)
        view.isAccessibilityElement = true
        view.accessibilityIdentifier = "booth.mixedIn"
        view.accessibilityLabel = name
        view.accessibilityTraits = enabled ? .button : [.button, .notEnabled]
        view.accessibilityRespondsToUserInteraction = enabled
        view.accessibilityCustomActions = enabled ? [UIAccessibilityCustomAction(name: name) { _ in
            action()
            return true
        }] : nil
    }

    final class Target: UIView {
        override func accessibilityActivate() -> Bool {
            guard let action = accessibilityCustomActions?.first else { return false }
            return action.actionHandler?(action) ?? false
        }

        #if DEBUG
        // XCUITest can send touches but has no API for invoking a named rotor action. In the UI-test
        // launch, a tap asks UIKit for the same accessibility activation as Voice Control.
        private let testsAccessibility = DebugFlags.string("StarhopBoothTestAccessibility") == "YES"

        override init(frame: CGRect) {
            super.init(frame: frame)
            if testsAccessibility {
                addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(testActivate)))
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        @objc private func testActivate() { _ = accessibilityActivate() }
        #endif

        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            #if DEBUG
            if testsAccessibility, point.y >= 52 { return super.point(inside: point, with: event) }
            #endif
            return false
        }
    }
}
#endif
