import StarhopCore
import SwiftUI

/// Tap Tempo (docs/milestones.md, M1 step 6): tap along with the song and Starhop counts the beats per
/// minute from the last eight taps; Use sets it as the song's BPM, an override no estimate replaces. A
/// pause of more than two seconds starts the count again. On the Mac, Space or any key taps too.
struct TapTempoSheet: View {
    let song: Song

    @Environment(LibraryActions.self) private var actions
    @Environment(\.dismiss) private var dismiss
    @State private var taps: [Date] = []
    @State private var pulse = 0
    @FocusState private var isFocused: Bool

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

    var body: some View {
        VStack(spacing: 20) {
            Text(.tapTempoTitle)
                .font(.headline)
            Text(verbatim: song.display.title)
                .font(.subheadline)
                .foregroundStyle(.ink2)
                .lineLimit(1)
            Button(action: tap) {
                VStack(spacing: 6) {
                    Text(verbatim: bpm.map(BPMText.format) ?? "–")
                        .font(.system(size: 56, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(bpm == nil ? Color.ink3 : Color.primary)
                        .contentTransition(.numericText())
                    Text(bpm == nil ? .tapTempoHint : .bpmUnit)
                        .font(.footnote)
                        .foregroundStyle(.ink2)
                }
                .frame(maxWidth: .infinity, minHeight: 200)
                .background(Color.surface1, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.starGold.opacity(pulse.isMultiple(of: 2) ? 0.15 : 0.6), lineWidth: 1.5)
                        .animation(.easeOut(duration: 0.15), value: pulse)
                }
                .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(.tapTempoTap))
            .accessibilityValue(Text(verbatim: bpm.map { BPMText.accessibilityLabel($0) } ?? ""))
            .accessibilityIdentifier("tapTempo.pad")
            HStack(spacing: 10) {
                Button(role: .cancel) { dismiss() }
                    .buttonStyle(.glass)
                    .keyboardShortcut(.cancelAction)
                Button(action: use) {
                    Text(.tapTempoUse(bpm.map { BPMText.format($0.rounded()) } ?? ""))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.goldInk)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Color.starGold, in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(bpm == nil)
                .opacity(bpm == nil ? 0.4 : 1)
            }
        }
        .padding(24)
        .frame(minWidth: 320)
        .background(Color.nightNavy)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress { press in
            // Escape and Return are Cancel and Use, not taps; every other key taps. They're answered here as
            // well as by the buttons' shortcuts above: on the iPad's keyboard the shortcuts alone left Escape
            // doing nothing (FeatureAuditTests).
            switch press.key {
            case .escape:
                dismiss()
            case .return:
                guard bpm != nil else { return .ignored }
                use()
            default:
                tap()
            }
            return .handled
        }
        .onAppear { isFocused = true }
        #if os(iOS)
        .presentationDetents([.medium])
        #endif
    }

    /// Use: the tempo tapped becomes the song's BPM, and the sheet closes. Nothing yet, without four taps.
    private func use() {
        guard let bpm else { return }
        actions.correctSong(song.id) { $0.bpmOverride = bpm.rounded() }
        dismiss()
    }

    private func tap() {
        let now = Date()
        if let last = taps.last, now.timeIntervalSince(last) > 2 { taps.removeAll() }
        withAnimation(Motion.standard.current) {
            taps.append(now)
            pulse += 1
        }
        Haptics.lightImpact()
    }
}
