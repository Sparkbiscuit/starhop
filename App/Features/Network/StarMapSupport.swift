import QuartzCore
import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// The Star Map's frame clock: a display link that runs only while something moves (a drag and the forces
/// round it, the morph, a camera spring, the pan's momentum, a fade), and pauses at rest, so nothing moves
/// and nothing is drawn when nothing happens. Up to 120 a second where the screen allows.
@MainActor
final class StarMapClock {
    var onTick: ((CFTimeInterval) -> Void)? {
        get { proxy.onTick }
        set { proxy.onTick = newValue }
    }

    private var link: CADisplayLink?
    private let proxy = Proxy()

    var isRunning: Bool { link.map { !$0.isPaused } ?? false }

    func start() {
        if link == nil {
            #if os(iOS)
            let link = CADisplayLink(target: proxy, selector: #selector(Proxy.tick(_:)))
            #else
            guard let link = NSScreen.main?.displayLink(target: proxy, selector: #selector(Proxy.tick(_:))) else { return }
            #endif
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            self.link = link
        }
        link?.isPaused = false
    }

    func stop() {
        link?.isPaused = true
    }

    /// Lets the display link go (the sky left, the model went): the run loop held it, and it the proxy, for
    /// the life of the app. `start()` makes a new one.
    func invalidate() {
        link?.invalidate()
        link = nil
    }

    isolated deinit {
        link?.invalidate()
    }

    /// The link holds its target strongly; the proxy keeps the model out of that.
    @MainActor
    private final class Proxy: NSObject {
        var onTick: ((CFTimeInterval) -> Void)?

        @objc func tick(_ link: CADisplayLink) {
            onTick?(CACurrentMediaTime())
        }
    }
}

extension Haptics {
    /// The pick-up of a dragged star.
    static func softImpact() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif
    }

    /// A long press that selects a star.
    static func mediumImpact() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }
}

#if os(macOS)
/// The Mac's scroll wheel and trackpad scroll over the Star Map (SwiftUI has no scroll-wheel gesture): a
/// local event monitor, live only while this view is in a window, that takes scroll events over the map's
/// own area and nothing else. A list, a scroll view or another window on top keeps its own. ⌘ zooms about
/// the pointer.
struct StarMapScrollCatcher: NSViewRepresentable {
    let onScroll: (CGSize, CGPoint, Bool) -> Void

    func makeNSView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onScroll = onScroll
        return view
    }

    func updateNSView(_ view: CatcherView, context: Context) {
        view.onScroll = onScroll
    }

    static func dismantleNSView(_ view: CatcherView, coordinator: ()) {
        view.stopMonitoring()
    }

    final class CatcherView: NSView {
        var onScroll: ((CGSize, CGPoint, Bool) -> Void)?
        private var monitor: Any?

        override var isFlipped: Bool { true }

        /// Never takes a click: it's only here to know where the map is.
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stopMonitoring()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                // Local monitors run on the main thread, with the event the app is about to dispatch.
                nonisolated(unsafe) let event = event
                let handled = MainActor.assumeIsolated { self?.handle(event) ?? false }
                return handled ? nil : event
            }
        }

        func stopMonitoring() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard let window, event.window === window, !isHiddenOrHasHiddenAncestor else { return false }
            let p = convert(event.locationInWindow, from: nil)
            guard bounds.contains(p) else { return false }
            // Only where the map itself is under the pointer: the view hit there must hold this one.
            if let content = window.contentView {
                let inSuper = content.superview?.convert(event.locationInWindow, from: nil) ?? event.locationInWindow
                if let hit = content.hitTest(inSuper), hit !== self, !isDescendant(of: hit) { return false }
            }
            var dx = event.scrollingDeltaX, dy = event.scrollingDeltaY
            if !event.hasPreciseScrollingDeltas {
                dx *= 10
                dy *= 10
            }
            onScroll?(CGSize(width: dx, height: dy), p, event.modifierFlags.contains(.command))
            return true
        }
    }
}
#endif

#if os(iOS)
/// An iPad trackpad's two-finger scroll over the Star Map. Touches never reach this view (it's only hit for
/// scroll events), so the map's own gestures and everything under it work as before.
struct StarMapScrollCatcher: UIViewRepresentable {
    let onScroll: (CGSize, CGPoint, Bool) -> Void
    let onEnd: () -> Void

    func makeUIView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onScroll = onScroll
        view.onEnd = onEnd
        return view
    }

    func updateUIView(_ view: CatcherView, context: Context) {
        view.onScroll = onScroll
        view.onEnd = onEnd
    }

    final class CatcherView: UIView {
        var onScroll: ((CGSize, CGPoint, Bool) -> Void)?
        var onEnd: (() -> Void)?
        private var last: CGPoint = .zero

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
            pan.allowedScrollTypesMask = .all
            pan.allowedTouchTypes = []
            addGestureRecognizer(pan)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            guard let event, event.type == .scroll else { return nil }
            return super.hitTest(point, with: event)
        }

        @objc private func panned(_ pan: UIPanGestureRecognizer) {
            switch pan.state {
            case .began:
                last = .zero
            case .changed:
                let t = pan.translation(in: self)
                onScroll?(CGSize(width: t.x - last.x, height: t.y - last.y), pan.location(in: self), false)
                last = t
            case .ended, .cancelled, .failed:
                onEnd?()
            default:
                break
            }
        }
    }
}
#endif

#if DEBUG
/// `-StarhopNetworkSynthetic <count>` (Debug): a made-up library of that many songs with keys, tempos and
/// chains of transitions, so the Star Map can be timed on 300 stars. Only the Star Map sees it.
enum StarMapDebug {
    /// `count` made-up songs, most with a key, the first `linked` (all, by default) in chains and branches.
    static func library(count: Int, linked: Int? = nil) -> (songs: [Song], transitions: [StarhopCore.Transition]) {
        var state: UInt64 = 0x5EED
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(UInt64(1) << 53)
        }
        let songs = (0..<count).map { i -> Song in
            let key = next() < 0.92 ? MusicalKey(tonic: Int(next() * 12), mode: next() < 0.55 ? .minor : .major) : nil
            return Song(
                id: String(format: "synthetic%04d", i), title: "Star \(i + 1)", artist: "Debug",
                bpmOverride: 100 + (next() * 40).rounded(), keyOverride: key
            )
        }
        var transitions: [StarhopCore.Transition] = []
        var seen: Set<String> = []
        for i in 1..<max(1, min(count, linked ?? count)) where next() < 0.85 {
            let from = songs[Int(next() * Double(i))].id, to = songs[i].id
            let t = StarhopCore.Transition(
                from: from, to: to, kind: next() < 0.1 ? .mashup : .transition, rating: Rating(Int(next() * 6)),
                status: next() < 0.6 ? .tested : .idea
            )
            if seen.insert(t.id).inserted { transitions.append(t) }
        }
        return (songs, transitions)
    }
}
#endif
