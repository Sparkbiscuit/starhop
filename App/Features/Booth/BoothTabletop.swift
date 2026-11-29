import StarhopCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Booth on an iPhone Duo half open (docs/design/booth.md, Tabletop): the hinge, read where iOS has it, and
/// the switch the layout sits behind. `BoothFold` (StarhopCore) turns the hinge and the fold's line into the
/// tabletop, the book or today's Booth; `BoothScreen` lays each out.
enum BoothTabletop {
    /// On since 2026-11-28, when the tabletop was shot half open on the iPhone Duo simulator (shots/duo-tabletop).
    /// Debug builds also take `-StarhopBoothTabletop`, which stands in for the hinge (`forced`).
    static var isEnabled: Bool {
        #if DEBUG
        if forced != nil { return true }
        #endif
        return true
    }

    #if DEBUG
    /// `-StarhopBoothTabletop tabletop|book[,<seconds>]` (Debug): half open at 110° with the fold across the
    /// middle of the window (or down it), whatever the device, so the layout can be seen at the closed size
    /// or on any simulator; with seconds, Booth opens flat and the stand-in hinge half opens that long
    /// after, for recording the swap. Any other value turns the tabletop on and reads the real hinge.
    private static let forcedValue = DebugFlags.string("StarhopBoothTabletop")?.lowercased()
    static let forced: String? = forcedValue?.split(separator: ",").first.map(String.init)
    static let forcedDelay: Double? = forcedValue?.split(separator: ",").dropFirst().first.flatMap { Double($0) }

    /// The stand-in hinge and fold for `forced`, on a window of `size`.
    static func forcedReading(size: CGSize) -> (hinge: BoothFold.Hinge, line: BoothFold.Line)? {
        let hinge = BoothFold.Hinge(status: .partiallyOpen, degrees: 110)
        switch forced {
        case "tabletop": return (hinge, .across(y: (size.height / 2).rounded()))
        case "book": return (hinge, .down(x: (size.width / 2).rounded()))
        default: return nil
        }
    }
    #endif
}

#if os(iOS)
/// Reads the hinge (`UIHingeInteraction`, iOS 27.1) and where the fold runs on the view, in the view's own
/// points, as the window turns and moves. The fold isn't in the hinge's update, so it's the line across the
/// middle of the screen's long side (the Duo's inner screen folds in half that way), turned into this view's
/// space. With no hinge (an iPhone, an iPad, iOS 27.0) it reports nil and Booth stays as it is.
struct BoothHingeReader: UIViewRepresentable {
    let onChange: (BoothFold.Hinge?, BoothFold.Line?) -> Void

    func makeUIView(context: Context) -> ReaderView {
        let view = ReaderView()
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: ReaderView, context: Context) {
        view.onChange = onChange
    }

    final class ReaderView: UIView {
        var onChange: ((BoothFold.Hinge?, BoothFold.Line?) -> Void)?
        private var hinge: BoothFold.Hinge?
        private var line: BoothFold.Line?
        private var interaction: UIInteraction?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            if #available(iOS 27.1, *) {
                let interaction = UIHingeInteraction { [weak self] _, update in
                    self?.hingeChanged(update.hinge)
                }
                addInteraction(interaction)
                self.interaction = interaction
            }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        @available(iOS 27.1, *)
        private func hingeChanged(_ value: UIHinge?) {
            hinge = value.map { BoothFold.Hinge(status: Self.status($0.status), radians: Double($0.angle)) }
            report()
        }

        @available(iOS 27.1, *)
        private static func status(_ status: UIHinge.Status) -> BoothFold.Hinge.Status {
            switch status {
            case .closed: .closed
            case .partiallyOpen: .partiallyOpen
            case .fullyOpen: .fullyOpen
            default: .unknown
            }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            measureFold()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            measureFold()
        }

        /// The fold on this view: across the middle of the screen's long side, in the screen's current
        /// orientation.
        private func measureFold() {
            guard let screen = window?.windowScene?.screen else {
                line = nil
                report()
                return
            }
            let bounds = screen.bounds
            let across = bounds.height >= bounds.width
            let fold = across
                ? CGRect(x: bounds.minX, y: bounds.midY, width: bounds.width, height: 0)
                : CGRect(x: bounds.midX, y: bounds.minY, width: 0, height: bounds.height)
            let local = convert(fold, from: screen.coordinateSpace)
            line = across ? .across(y: Double(local.midY)) : .down(x: Double(local.midX))
            report()
        }

        private var reported: (BoothFold.Hinge?, BoothFold.Line?)?

        private func report() {
            if let reported, reported.0 == hinge, reported.1 == line { return }
            reported = (hinge, line)
            let hinge = hinge, line = line
            // Out of the layout pass that measured it.
            Task { @MainActor [weak self] in self?.onChange?(hinge, line) }
        }
    }
}
#endif
