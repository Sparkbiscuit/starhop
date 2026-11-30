import StarhopCore
import SwiftUI

/// Tap Tempo (docs/milestones.md, M1 step 6): tap along with the song and Starhop counts the beats per
/// minute from the last eight taps; Use sets it as the song's BPM, an override no estimate replaces. A
/// pause of more than two seconds starts the count again. On the Mac, Space or any key taps too.
///
/// The look (desk/2026-11-28-app-audit.md, group B; art-bar rule 16): the whole sheet is the pad, with no
/// box. Before a tap it says "Tap along with the beat"; after four, the BPM large in the middle with "BPM"
/// under it. Each tap sends one gold ring out from the finger (with Reduce Motion the number flashes gold
/// instead), and eight beat dots fill as the taps land, emptying after two seconds without one. Cancel and
/// Use are words at the foot, stacked full width at accessibility sizes.
struct TapTempoSheet: View {
    let song: Song

    @Environment(LibraryActions.self) private var actions
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorSchemeContrast) private var contrast
    #if os(iOS)
    @Environment(AppModel.self) private var app
    #endif
    @State private var taps: [Date] = []
    /// The beat dots filled: one per tap, round the eight, none again after two seconds without a tap.
    @State private var beats = 0
    @State private var rings: [TapRing] = []
    @State private var ringCount = 0
    /// With Reduce Motion, the number's gold flash in place of a ring.
    @State private var flash = false
    @State private var isTouching = false
    @State private var padSize: CGSize = .zero
    @State private var emptying: Task<Void, Never>?
    @FocusState private var isFocused: Bool
    /// What the iPad's sheet is sized to (measured on iOS only).
    @State private var fit = TapFit()

    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 72
    @ScaledMetric(relativeTo: .title3) private var hintSize: CGFloat = 20
    @ScaledMetric(relativeTo: .subheadline) private var unitSize: CGFloat = 15
    @ScaledMetric(relativeTo: .body) private var footSize: CGFloat = 17

    /// Beats per minute from the taps' mean interval, once there are four.
    static func bpm(_ taps: [Date]) -> Double? {
        guard taps.count >= 4 else { return nil }
        let recent = taps.suffix(9)
        let intervals = zip(recent.dropFirst(), recent).map { $0.timeIntervalSince($1) }
        let mean = intervals.reduce(0, +) / Double(intervals.count)
        guard mean > 0 else { return nil }
        return (60 / mean * 10).rounded() / 10
    }

    private var bpm: Double? { Self.bpm(taps) }

    /// Accessibility sizes: the song's title wraps and the foot's words stack.
    private var wraps: Bool { dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        VStack(spacing: 0) {
            pad
            foot
                .padding(.horizontal, 20)
                .padding(.bottom, wraps ? 12 : 8)
                .measured(\.foot, in: $fit)
        }
        #if os(macOS)
        .frame(width: 420, height: 460)
        #else
        .frame(minWidth: 320)
        #endif
        .background(Color.nightNavy)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress { press in
            // Escape and Return are Cancel and Use, not taps; every other key taps. They're answered here as
            // well as by the buttons' shortcuts below: on the iPad's keyboard the shortcuts alone left Escape
            // doing nothing (FeatureAuditTests).
            switch press.key {
            case .escape:
                dismiss()
            case .return:
                guard bpm != nil else { return .ignored }
                use()
            default:
                tap(at: CGPoint(x: padSize.width / 2, y: padSize.height / 2))
            }
            return .handled
        }
        .onAppear {
            isFocused = true
            #if DEBUG
            debugTaps()
            #endif
        }
        .onDisappear { emptying?.cancel() }
        #if os(iOS)
        // In a compact window (the phone), half the screen, and room for the words at accessibility sizes,
        // where half overprinted the titles. In a regular one (the iPad), a centred sheet sized to what it
        // holds, as the Mac's (420 by 460), taller only when the type needs it: as a half-height sheet it sat
        // left of centre in portrait and low in landscape (the group B gate). The medium detent there cut the
        // sized sheet in half, so it's the window's size class that asks, not the sheet's (compact on iPad).
        .presentationDetents(app.isCompact && !wraps ? [.medium] : [.large])
        // The ideal frame carries the size too: its change has the system ask the sizing again.
        .frame(idealWidth: 420, idealHeight: fit.height)
        .presentationSizing(MeasuredSheetSizing(width: 420, height: fit.height))
        #endif
    }

    // MARK: - The pad

    /// The whole sheet above the foot: touch anywhere to tap.
    private var pad: some View {
        ZStack {
            surface
            VStack(spacing: 0) {
                header
                    .padding(.top, 24)
                    .measured(\.header, in: $fit)
                    .accessibilitySortPriority(2)
                Spacer(minLength: 16)
                reading
                    .measured(\.reading, in: $fit)
                    .accessibilityHidden(true)
                dots
                    .padding(.top, 22)
                    .measured(\.dots, in: $fit)
                    .accessibilityHidden(true)
                Spacer(minLength: 16)
            }
            .padding(.horizontal, 20)
            .allowsHitTesting(false)
            ringLayer
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { padSize = $0 }
    }

    /// What takes the taps, and what VoiceOver calls the pad.
    private var surface: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                // On touch down, not up: the beat is where the finger lands.
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard !isTouching else { return }
                        isTouching = true
                        tap(at: value.startLocation)
                    }
                    .onEnded { _ in isTouching = false }
            )
            .accessibilityElement()
            .accessibilityLabel(Text(.tapTempoTap))
            .accessibilityValue(Text(verbatim: bpm.map { BPMText.accessibilityLabel($0) } ?? ""))
            .accessibilityHint(Text(.tapTempoHint))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { tap(at: CGPoint(x: padSize.width / 2, y: padSize.height / 2)) }
            #if os(iOS)
            // With VoiceOver on, taps on the pad still land as taps, in time.
            .accessibilityDirectTouch(options: .silentOnTouch)
            #endif
            .accessibilitySortPriority(1)
            .accessibilityIdentifier("tapTempo.pad")
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text(.tapTempoTitle)
                .font(.headline)
                .foregroundStyle(.ink1)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: song.display.title)
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(wraps ? nil : 1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.center)
    }

    /// The hint before four taps, the BPM after. Both are always laid out, so the dots under them never move.
    private var reading: some View {
        ZStack {
            Text(.tapTempoHint)
                .font(.system(size: hintSize))
                .foregroundStyle(.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(bpm == nil ? 1 : 0)
            VStack(spacing: 0) {
                Text(verbatim: bpm.map(BPMText.format) ?? "000")
                    .font(.system(size: min(numberSize, 120), weight: .semibold).monospacedDigit())
                    .foregroundStyle(flash ? Color.goldText : Color.ink1)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(.bpmUnit)
                    .font(.system(size: unitSize))
                    .foregroundStyle(.ink2)
            }
            .opacity(bpm == nil ? 0 : 1)
        }
        .animation(Motion.standard.animation(reduceMotion: reduceMotion), value: bpm == nil)
    }

    /// Eight beats, filling gold as the taps land.
    private var dots: some View {
        HStack(spacing: 12) {
            ForEach(0..<8, id: \.self) { beat in
                Circle()
                    .fill(beat < beats ? Color.starGold : Color.clear)
                    .overlay {
                        if beat >= beats {
                            Circle().strokeBorder(contrast == .increased ? Color.ink2 : Color.ink3, lineWidth: 1.5)
                        }
                    }
                    .frame(width: 9, height: 9)
            }
        }
        .animation(.easeOut(duration: 0.12), value: beats)
    }

    /// The rings, each out from where its tap landed.
    private var ringLayer: some View {
        TimelineView(.animation(paused: rings.isEmpty)) { timeline in
            Canvas { context, _ in
                let now = timeline.date
                for ring in rings {
                    let progress = min(1, max(0, now.timeIntervalSince(ring.start) / TapRing.duration))
                    guard progress < 1 else { continue }
                    // Out fast, then easing: 1 − (1 − p)².
                    let eased = 1 - (1 - progress) * (1 - progress)
                    let radius = 8 + (TapRing.diameter / 2 - 8) * eased
                    let rect = CGRect(x: ring.point.x - radius, y: ring.point.y - radius, width: radius * 2, height: radius * 2)
                    context.opacity = 1 - progress
                    context.stroke(Path(ellipseIn: rect), with: .color(.starGold), lineWidth: 2)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: - The foot

    /// Cancel leading as the system's glass button, Use trailing as the gold prominent glass with goldInk words,
    /// disabled until four taps (2026-11-29; words on the night until then: glass buttons are the native iOS 26
    /// and macOS 26 controls, not the filled pills art-bar.md 16 means). At accessibility sizes they stack, full
    /// width, Use first.
    @ViewBuilder
    private var foot: some View {
        if wraps {
            VStack(spacing: 10) {
                useButton
                cancelButton
            }
            .padding(.vertical, 6)
        } else {
            HStack {
                cancelButton
                Spacer(minLength: 16)
                useButton
            }
            .frame(minHeight: 56)
        }
    }

    private var cancelButton: some View {
        Button(role: .cancel) { dismiss() } label: {
            Text(.actionCancel)
                .font(.system(size: footSize))
                .foregroundStyle(.ink1)
                .frame(maxWidth: wraps ? .infinity : nil)
        }
        .buttonStyle(.glass)
        .controlSize(.large)
        .keyboardShortcut(.cancelAction)
    }

    private var useButton: some View {
        Button(action: use) {
            ZStack(alignment: .trailing) {
                // The room "Use 888" needs, so the word doesn't grow when the number arrives.
                if !wraps {
                    Text(.tapTempoUseTempo("888")).hidden()
                }
                Text(.tapTempoUseTempo(bpm.map { BPMText.format($0.rounded()) } ?? ""))
                    .foregroundStyle(bpm == nil ? Color.ink3 : Color.goldInk)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.system(size: footSize, weight: .semibold))
            .frame(maxWidth: wraps ? .infinity : nil)
        }
        .buttonStyle(.glassProminent)
        .tint(.starGold)
        .controlSize(.large)
        .keyboardShortcut(.defaultAction)
        .disabled(bpm == nil)
        .accessibilityIdentifier("tapTempo.use")
    }

    // MARK: - Tapping

    /// Use: the tempo tapped becomes the song's BPM, and the sheet closes. Nothing yet, without four taps.
    private func use() {
        guard let bpm else { return }
        actions.correctSong(song.id) { $0.bpmOverride = bpm.rounded() }
        dismiss()
    }

    private func tap(at point: CGPoint) {
        let now = Date()
        if let last = taps.last, now.timeIntervalSince(last) > 2 {
            taps.removeAll()
            beats = 0
        }
        withAnimation(Motion.standard.current) {
            taps.append(now)
        }
        beats = beats % 8 + 1
        if reduceMotion {
            flash = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(150))
                flash = false
            }
        } else {
            rings.removeAll { now.timeIntervalSince($0.start) >= TapRing.duration }
            ringCount += 1
            rings.append(TapRing(id: ringCount, point: point, start: now))
        }
        Haptics.lightImpact()
        // The dots empty after two seconds without a tap; the rings that are done go, so nothing animates on.
        emptying?.cancel()
        emptying = Task { @MainActor in
            try? await Task.sleep(for: .seconds(TapRing.duration + 0.1))
            guard !Task.isCancelled else { return }
            rings.removeAll()
            try? await Task.sleep(for: .seconds(2 - TapRing.duration - 0.1))
            guard !Task.isCancelled else { return }
            beats = 0
        }
    }

    #if DEBUG
    /// `-StarhopTapTempoBPM <bpm>`: opens with six taps at that tempo, for the shots (the dots stay full).
    private func debugTaps() {
        guard let value = DebugFlags.double("StarhopTapTempoBPM"), value > 0 else { return }
        let now = Date()
        taps = (0..<6).map { now.addingTimeInterval(-Double(5 - $0) * 60 / value) }
        beats = 6
    }
    #endif
}

/// One tap's ring, out from where it landed (to 120pt across, fading over half a second).
private struct TapRing: Identifiable {
    static let duration: TimeInterval = 0.5
    static let diameter: CGFloat = 120

    let id: Int
    let point: CGPoint
    let start: Date
}

/// The heights the iPad's sheet is sized to: the pad's header, reading and dots, and the foot.
private struct TapFit: Equatable {
    var header: CGFloat = 0
    var reading: CGFloat = 0
    var dots: CGFloat = 0
    var foot: CGFloat = 0

    /// What it holds with room to tap around it, and never less than the Mac's 460.
    var height: CGFloat {
        max(460, (header + reading + dots + foot + 2 * 48).rounded(.up))
    }
}

private extension View {
    /// Keeps this view's height in `fit` at `part` (iOS, where the sheet is sized to it).
    @ViewBuilder
    func measured(_ part: WritableKeyPath<TapFit, CGFloat>, in fit: Binding<TapFit>) -> some View {
        #if os(iOS)
        onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fit.wrappedValue[keyPath: part] = $0 }
        #else
        self
        #endif
    }
}
