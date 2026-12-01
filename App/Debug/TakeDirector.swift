#if DEBUG
import QuartzCore
import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Performs the capture scripts in docs/marketing/store/video.md on the app's own controls.
/// Use the scratch demo library with `-StarhopDemoStore YES`. On the Mac also pass `-StarhopScratch YES`.
/// The first display frame of the prepared take starts the clock, so opening the library or presenting
/// the recording window doesn't eat into the lead.
@MainActor
@Observable
final class TakeDirector {
    enum Surface {
        case map, library, crossfader, jot, set, paste, booth
    }

    enum Name: String {
        case skyArrive = "sky-arrive"
        case oneSong = "onesong"
        case boothMix = "booth-mix"
        case route, song, keys
        case jotFlames = "jot-flames"
        case jotType = "jot-type"
        case skyEnd = "sky-end"
        case setChart = "set-chart"
        case paste
        case duoFold = "duo-fold"

        var surface: Surface {
            switch self {
            case .skyArrive, .oneSong, .route, .keys, .skyEnd: .map
            case .song: .library
            case .boothMix: .crossfader
            case .jotFlames, .jotType: .jot
            case .setChart: .set
            case .paste: .paste
            case .duoFold: .booth
            }
        }

        /// Every take is on App Preview v3's music, 126 BPM (video.md).
        var bpm: Double { 126 }

        var script: String {
            switch self {
            case .skyArrive: "0: intro"
            case .oneSong: "0: oneSong\n4: cherryLightsCard"
            case .boothMix: "0: hold\n8: mixedIn\n12: hold"
            // Path From Here, toward the request: one hop a beat through bar 16 (preview v3).
            case .route: "0: velvetStatic\n3: route"
            case .song: "0: song\n4: mixesInto"
            case .keys: "0: keys"
            // A point every two beats from bar 7, then Save on bar 9, the turn (preview v3).
            case .jotFlames: "0: rating 1\n2: rating 2\n4: rating 3\n6: rating 4\n8: save"
            case .jotType:
                ((0..<Self.jotLine.count).map { index in
                    "\(Double(index) / 4): type \(index + 1)"
                } + [Self.ratings(from: 16)]).joined(separator: "\n")
            case .skyEnd: "0: cherryLights"
            case .setChart: "0: flowChart\n4: setChain"
            case .paste: (0..<5).map { "\($0): pasteLine \($0 + 1)" }.joined(separator: "\n")
            case .duoFold: "0: fold"
            }
        }

        static let jotLine = "Say It Slower > Cherry Lights"

        private static func ratings(from beat: Int) -> String {
            (1...4).map { "\(beat + $0 - 1): rating \($0)" }.joined(separator: "\n")
        }
    }

    enum Action {
        case command(Command)
        case type(Int), rating(Int), pasteLine(Int)

        enum Command: String {
            case intro, oneSong, cherryLightsCard, hold, mixedIn, route, velvetStatic, song, mixesInto, keys
            case cherryLights, flowChart, setChain, fold, save
            /// The cap travels before the beat where the mix is confirmed.
            case prepareFader
        }

        init?(_ text: String) {
            if let command = Command(rawValue: text) {
                self = .command(command)
                return
            }
            let parts = text.split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let number = Int(parts[1]) else { return nil }
            switch parts[0] {
            case "type": self = .type(number)
            case "rating": self = .rating(number)
            case "pasteLine": self = .pasteLine(number)
            default: return nil
            }
        }
    }

    static let selected: TakeDirector? = {
        guard let value = DebugFlags.string("StarhopTake") else { return nil }
        guard DebugFlags.isDemoStore, let name = Name(rawValue: value),
              let timing = TakeTiming(
                  bpm: DebugFlags.string("StarhopTakeBPM").map { Double($0) ?? .nan } ?? name.bpm,
                  lead: DebugFlags.string("StarhopTakeLead").map { Double($0) ?? .nan } ?? 3
              ), let cues = TakeCue.parse(name.script, action: Action.init) else {
            NSLog("StarhopTake: cannot run %@. Use a named demo take and allow two beats of lead.", value)
            return nil
        }
        return TakeDirector(name: name, timing: timing, cues: cues)
    }()

    let name: Name
    let timing: TakeTiming
    fileprivate let cues: [TakeCue<Action>]
    @ObservationIgnored fileprivate var didStart = false
    private(set) var mixesIntoScrollSeconds: Double?

    private init(name: Name, timing: TakeTiming, cues: [TakeCue<Action>]) {
        self.name = name
        self.timing = timing
        self.cues = cues
    }

    /// The song take scrolls Mixes Into to the top over four beats, so Low Orbit's row is there for bar 12.
    func scrollToMixesInto() { mixesIntoScrollSeconds = 4 * timing.secondsPerBeat }
}

extension View {
    /// Mounts the clock in the surface being recorded, including a sheet or Booth's own window.
    @ViewBuilder
    func takeDirector(
        _ surface: TakeDirector.Surface, ready: Bool = true, faderTravel: Double = 0,
        perform: @escaping (TakeDirector.Action, TakeTiming) -> Void
    ) -> some View {
        if let take = TakeDirector.selected, take.name.surface == surface {
            background {
                TakeFrameSource(take: take, ready: ready, faderTravel: faderTravel, perform: perform)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        } else {
            self
        }
    }
}

#if os(iOS)
private typealias TakeWindow = UIWindow
private typealias TakeNativeView = UIView
#else
private typealias TakeWindow = NSWindow
private typealias TakeNativeView = NSView
#endif

/// Uses the display's monotonic timestamps both to cue the actions and to show white for 50 ms (three 60 Hz
/// refreshes): `simctl io recordVideo` writes frames only when the screen changes, and it missed a single
/// 120 Hz refresh (the art director's gate, 2026-12-01).
private struct TakeFrameSource {
    let take: TakeDirector
    let ready: Bool
    let faderTravel: Double
    let perform: (TakeDirector.Action, TakeTiming) -> Void

    @MainActor
    final class View: TakeNativeView {
        var source: TakeFrameSource?
        private var link: CADisplayLink?
        private var firstFrame: CFTimeInterval?
        private var nextCue = 0
        private var didFlash = false
        private var didPrepareFader = false
        private var flash: TakeNativeView?
        private var flashUntil: CFTimeInterval = 0
        private static let flashSeconds: CFTimeInterval = 3.0 / 60

        #if os(iOS)
        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }
        #else
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            attach()
        }
        #endif

        func attach() {
            guard let window, let source, !source.take.didStart, link == nil else { return }
            let target = Tick(view: self)
            #if os(iOS)
            let link = CADisplayLink(target: target, selector: #selector(Tick.frame(_:)))
            #else
            let link = window.displayLink(target: target, selector: #selector(Tick.frame(_:)))
            #endif
            // The capture is 60 fps where available.
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
            link.add(to: .main, forMode: .common)
            self.link = link
            #if os(macOS)
            if source.take.name == .boothMix, let size = DebugFlags.size("StarhopWindowSize") {
                window.setContentSize(size)
                window.center()
            }
            #endif
        }

        func stop() {
            link?.invalidate()
            link = nil
            flash?.removeFromSuperview()
            flash = nil
        }

        private func frame(at timestamp: CFTimeInterval) {
            if flash != nil, timestamp >= flashUntil {
                flash?.removeFromSuperview()
                flash = nil
            }
            guard let source, let window else { stop(); return }
            let take = source.take
            if firstFrame == nil {
                guard !take.didStart else { stop(); return }
                guard source.ready else { return }
                take.didStart = true
                firstFrame = timestamp
            }
            guard let firstFrame else { return }
            let elapsed = timestamp - firstFrame
            let timing = take.timing
            if !didFlash, elapsed >= timing.seconds(at: -2) {
                didFlash = true
                flash = Self.flash(in: window)
                flashUntil = timestamp + Self.flashSeconds
            }
            while nextCue < take.cues.count {
                let cue = take.cues[nextCue]
                let deadline = timing.seconds(at: cue.beat)
                if case .command(.mixedIn) = cue.action, !didPrepareFader, elapsed >= deadline - source.faderTravel {
                    didPrepareFader = true
                    source.perform(.command(.prepareFader), timing)
                }
                guard elapsed >= deadline else { break }
                nextCue += 1
                source.perform(cue.action, timing)
            }
            if nextCue == take.cues.count, flash == nil { stop() }
        }

        private static func flash(in window: TakeWindow) -> TakeNativeView? {
            #if os(iOS)
            let flash = UIView(frame: window.bounds)
            flash.backgroundColor = .white
            flash.isUserInteractionEnabled = false
            flash.accessibilityElementsHidden = true
            window.addSubview(flash)
            #else
            // Cover the title bar too, in the same window the art director records.
            guard let frame = window.contentView?.superview else { return nil }
            let flash = NSView(frame: frame.bounds)
            flash.wantsLayer = true
            flash.layer?.backgroundColor = NSColor.white.cgColor
            frame.addSubview(flash, positioned: .above, relativeTo: nil)
            #endif
            return flash
        }

        @MainActor
        private final class Tick: NSObject {
            weak var view: View?

            init(view: View) { self.view = view }

            @objc func frame(_ link: CADisplayLink) {
                guard let view else { link.invalidate(); return }
                view.frame(at: link.targetTimestamp)
            }
        }
    }
}

#if os(iOS)
extension TakeFrameSource: UIViewRepresentable {
    func makeUIView(context: Context) -> View { View() }

    func updateUIView(_ view: View, context: Context) {
        view.source = self
        view.attach()
    }

    static func dismantleUIView(_ view: View, coordinator: ()) { view.stop() }
}
#else
extension TakeFrameSource: NSViewRepresentable {
    func makeNSView(context: Context) -> View { View() }

    func updateNSView(_ view: View, context: Context) {
        view.source = self
        view.attach()
    }

    static func dismantleNSView(_ view: View, coordinator: ()) { view.stop() }
}
#endif
#endif
