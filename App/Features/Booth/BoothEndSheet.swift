import StarhopCore
import SwiftUI

/// End (docs/design/booth.md, Back and End): tonight's constellation, large, with the count ("14 songs,
/// 2h 10m"); Save as a Set (the primary, gold); Save New Transitions when untried pairs were played (pick
/// from a list, each saved as played); End Night; Keep Going. Ending without saving keeps the night in
/// Booth's history for seven days.
struct BoothEndSheet: View {
    let metrics: BoothMetrics
    let onEnd: () -> Void

    @Environment(BoothModel.self) private var booth
    @Environment(LibraryModel.self) private var library
    @Environment(LibraryActions.self) private var actions
    @Environment(\.proGate) private var proGate
    @Environment(\.dismiss) private var dismiss
    @State private var savedSet = false
    @State private var savedTransitions = false
    @State private var isPickingPairs = false
    /// The untried pairs ticked to save, by "from>to".
    @State private var picked: Set<String> = []

    private var pairs: [(from: String, to: String)] {
        booth.untriedPairs
    }

    var body: some View {
        let constellation = BoothConstellation.make(night: booth.night, library: library)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(.boothEndTitle)
                    .font(.booth(metrics.upNext, weight: .bold))
                    .foregroundStyle(Color.boothInk)
                    .accessibilityAddTraits(.isHeader)
                GeometryReader { proxy in
                    let count = max(constellation.stars.count - 1, 1)
                    let spacing = min(56, max(14, (proxy.size.width - 24) / CGFloat(count)))
                    BoothConstellation(
                        stars: constellation.stars, lines: constellation.lines, spacing: spacing,
                        starSize: 9, nowSize: 14, height: 72
                    )
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                .frame(height: 72)
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let songs = String(localized: .boothEndSongs(booth.night?.played.count ?? 0))
                    let length = booth.night?.duration(at: context.date) ?? 0
                    // "3 songs" under a minute, not "3 songs, 0m" (desk 2026-11-17-booth).
                    Group {
                        if length < 60 {
                            Text(verbatim: songs)
                        } else {
                            Text(.boothEndCount(songs, BoothText.nightLength(length)))
                        }
                    }
                    .font(.booth(metrics.secondary))
                    .foregroundStyle(Color.boothInk2)
                }
                VStack(spacing: 12) {
                    Button {
                        // A new set, so the free plan's one may be taken.
                        guard proGate(.newSet), booth.saveAsSet(using: actions) != nil else { return }
                        savedSet = true
                        BoothHaptics.success()
                    } label: {
                        Label {
                            Text(savedSet ? .boothSaveTransitionsSaved : .boothEndSaveSet)
                        } icon: {
                            Image(systemName: savedSet ? "checkmark" : "list.number")
                        }
                        .font(.booth(metrics.reason, weight: .semibold))
                        .foregroundStyle(Color.goldInk)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(Color.starGold, in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .disabled(savedSet || booth.night?.played.isEmpty != false)
                    .accessibilityIdentifier("booth.end.saveSet")
                    if !pairs.isEmpty || savedTransitions {
                        Button {
                            picked = Set(pairs.map { "\($0.from)>\($0.to)" })
                            isPickingPairs = true
                        } label: {
                            Label {
                                Text(savedTransitions ? .boothSaveTransitionsSaved : .boothEndSaveTransitions)
                            } icon: {
                                Image(systemName: savedTransitions ? "checkmark" : "square.and.pencil")
                            }
                            .font(.booth(metrics.reason, weight: .semibold))
                            .foregroundStyle(Color.boothInk)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Color.surface3, in: Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(savedTransitions)
                        .accessibilityIdentifier("booth.end.saveTransitions")
                    }
                    Button {
                        onEnd()
                    } label: {
                        Text(.boothEndEndNight)
                            .font(.booth(metrics.reason, weight: .semibold))
                            .foregroundStyle(Color.boothInk)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .background(Color.surface1, in: Capsule())
                            .overlay { Capsule().strokeBorder(Color.surface3, lineWidth: metrics.border) }
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("booth.end.endNight")
                    Button {
                        dismiss()
                    } label: {
                        Text(.boothEndKeepGoing)
                            .font(.booth(metrics.reason, weight: .semibold))
                            .foregroundStyle(Color.boothInk2)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("booth.end.keepGoing")
                }
                .padding(.top, 8)
                BoothRecentNights(metrics: metrics, allowsResume: false)
            }
            .padding(metrics.margin)
            .padding(.top, 8)
        }
        .background(Color.boothBlack)
        .preferredColorScheme(.dark)
        #if os(iOS)
        .presentationDetents([.large])
        #else
        .frame(width: 520, height: 600)
        #endif
        .sheet(isPresented: $isPickingPairs) {
            pairList
                // Save asks the free plan, over the list.
                .presentsPlans()
        }
    }

    /// Save New Transitions: each untried pair, ticked, with Save.
    private var pairList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(.boothEndSaveTransitions)
                    .font(.booth(metrics.secondary, weight: .bold))
                    .foregroundStyle(Color.boothInk)
                Spacer()
                Button(role: .close) { isPickingPairs = false }
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                        pairRow(pair)
                    }
                }
            }
            Button {
                let chosen = pairs.filter { picked.contains("\($0.from)>\($0.to)") }
                // Untried pairs, so each is a new transition for the free plan's 20.
                guard proGate(.newTransitions(chosen.count)) else { return }
                booth.saveTransitions(chosen, using: actions)
                savedTransitions = true
                isPickingPairs = false
                BoothHaptics.success()
            } label: {
                Text(.boothSaveTransitionsSave)
                    .font(.booth(metrics.reason, weight: .semibold))
                    .foregroundStyle(Color.goldInk)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Color.starGold, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(picked.isEmpty)
            .accessibilityIdentifier("booth.end.savePairs")
        }
        .padding(metrics.margin)
        .background(Color.boothBlack)
        .preferredColorScheme(.dark)
        #if os(macOS)
        .frame(width: 520, height: 560)
        #endif
    }

    private func pairRow(_ pair: (from: String, to: String)) -> some View {
        let key = "\(pair.from)>\(pair.to)"
        let isOn = picked.contains(key)
        let from = library.song(pair.from), to = library.song(pair.to)
        return Button {
            if isOn { picked.remove(key) } else { picked.insert(key) }
            Haptics.selection()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.booth(metrics.reason, weight: .semibold))
                    .foregroundStyle(isOn ? Color.boothInk : Color.ink3)
                    // The row's selected trait says it; the glyph would be read by name.
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: from?.display.title ?? "")
                        .font(.booth(metrics.reason, weight: .semibold))
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.turn.down.right")
                            .accessibilityHidden(true)
                        Text(verbatim: to?.display.title ?? "")
                            .lineLimit(1)
                    }
                    .font(.booth(metrics.reason))
                    .foregroundStyle(Color.boothInk2)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color.boothInk)
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(Color.surface1, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The night's list, from a tap on the constellation: every song played, Now last, and Back to Here on
/// each one before it, which goes back as far as that.
struct BoothNightList: View {
    let metrics: BoothMetrics

    @Environment(BoothModel.self) private var booth
    @Environment(LibraryModel.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let played = booth.night?.played ?? []
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(.boothEndTitle)
                    .font(.booth(metrics.secondary, weight: .bold))
                    .foregroundStyle(Color.boothInk)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(role: .close) { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(played.enumerated()), id: \.offset) { index, step in
                        row(index: index, count: played.count, songID: step.songID)
                    }
                }
            }
            .defaultScrollAnchor(.bottom)
        }
        .padding(metrics.margin)
        .background(Color.boothBlack)
        .preferredColorScheme(.dark)
        #if os(iOS)
        .presentationDetents([.medium, .large])
        #else
        .frame(width: 520, height: 560)
        #endif
    }

    private func row(index: Int, count: Int, songID: String) -> some View {
        let song = library.song(songID)
        let isNow = index == count - 1
        return HStack(spacing: 12) {
            HStack(spacing: 12) {
            Text(verbatim: "\(index + 1)")
                .font(.booth(metrics.reason, design: .monospaced))
                .foregroundStyle(Color.ink3)
                .frame(minWidth: 28, alignment: .trailing)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: song?.display.title ?? "")
                    .font(.booth(metrics.reason, weight: isNow ? .bold : .semibold))
                    .foregroundStyle(Color.boothInk)
                    .lineLimit(1)
                Text(verbatim: song?.display.artists ?? "")
                    .font(.booth(metrics.reason * 0.85))
                    .foregroundStyle(Color.boothInk2)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            BoothKeyBadge(key: song?.effectiveKey, size: metrics.reason * 0.85, songID: song?.id)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(.boothSpokenStar(song?.display.title ?? "", index + 1, count)))
            if !isNow {
                Button {
                    booth.back(to: index)
                    dismiss()
                } label: {
                    Text(.boothBackHere)
                        .font(.booth(metrics.reason * 0.85, weight: .semibold))
                        .foregroundStyle(Color.boothInk)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Color.surface3, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 64)
        .background(isNow ? Color.surface2 : Color.surface1, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
