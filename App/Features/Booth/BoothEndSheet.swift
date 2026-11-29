import StarhopCore
import SwiftUI

/// End (docs/design/booth.md, Back and End): tonight's constellation, large, with the count ("14 songs,
/// 2h 10m"); then its actions as words with their glyphs, on black: Save as a Set (the primary, the largest
/// and brightest), Save New Transitions when untried pairs were played (pick from a list, each saved as
/// played), End Night, Keep Going. No pills, no fills (art-bar.md, 16). Ending without saving keeps the
/// night in Booth's history for seven days.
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
                    // The night's whole width, first star to Now: the stars spread to fill the sheet.
                    let spacing = max(14, (proxy.size.width - 14 - 16) / CGFloat(count))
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
                    .frame(maxWidth: .infinity, alignment: .center)
                }
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        // A new set, so the free plan's one may be taken.
                        guard proGate(.newSet), booth.saveAsSet(using: actions) != nil else { return }
                        savedSet = true
                        BoothHaptics.success()
                    } label: {
                        BoothWordsLabel(
                            text: savedSet ? .boothSaveTransitionsSaved : .boothEndSaveSet,
                            glyph: savedSet ? "checkmark" : "list.number",
                            size: metrics.secondary, weight: .semibold, color: .goldText
                        )
                    }
                    .buttonStyle(PressableButtonStyle())
                    .disabled(savedSet || booth.night?.played.isEmpty != false)
                    .accessibilityIdentifier("booth.end.saveSet")
                    if !pairs.isEmpty || savedTransitions {
                        Button {
                            picked = Set(pairs.map { "\($0.from)>\($0.to)" })
                            isPickingPairs = true
                        } label: {
                            BoothWordsLabel(
                                text: savedTransitions ? .boothSaveTransitionsSaved : .boothEndSaveTransitions,
                                glyph: savedTransitions ? "checkmark" : "square.and.pencil",
                                size: metrics.barText, color: .boothInk
                            )
                        }
                        .buttonStyle(PressableButtonStyle())
                        .disabled(savedTransitions)
                        .accessibilityIdentifier("booth.end.saveTransitions")
                    }
                    Button {
                        onEnd()
                    } label: {
                        BoothWordsLabel(text: .boothEndEndNight, glyph: "moon.stars", size: metrics.barText, color: .boothInk)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityIdentifier("booth.end.endNight")
                    Button {
                        dismiss()
                    } label: {
                        BoothWordsLabel(text: .boothEndKeepGoing, glyph: "arrow.forward", size: metrics.barText, color: .boothInk2)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("booth.end.keepGoing")
                }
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

    /// Save New Transitions: each untried pair, ticked, then Save.
    private var pairList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(.boothEndSaveTransitions)
                    .font(.booth(metrics.secondary, weight: .bold))
                    .foregroundStyle(Color.boothInk)
                Spacer()
                BoothCloseButton { isPickingPairs = false }
            }
            ScrollView {
                VStack(spacing: 4) {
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
                BoothWordsLabel(
                    text: .boothSaveTransitionsSave, glyph: "square.and.arrow.down", size: metrics.secondary,
                    weight: .semibold, color: picked.isEmpty ? .ink3 : .boothInk
                )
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

    /// A pair: the tick, then the song played and, under it, the one mixed into. No box round it.
    private func pairRow(_ pair: (from: String, to: String)) -> some View {
        let key = "\(pair.from)>\(pair.to)"
        let isOn = picked.contains(key)
        let from = library.song(pair.from), to = library.song(pair.to)
        return Button {
            if isOn { picked.remove(key) } else { picked.insert(key) }
            Haptics.selection()
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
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
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Close, in Booth's sheets: the word, plain, in `boothInk2` (the system's close role draws a capsule on the
/// Mac). Escape closes too.
struct BoothCloseButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(.boothClose)
                .font(.booth(13, weight: .medium))
                .foregroundStyle(Color.boothInk2)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .accessibilityIdentifier("booth.close")
    }
}

/// An action in Booth's sheets: its glyph and its words, no fill, no border, at least 56pt tall.
struct BoothWordsLabel: View {
    let text: LocalizedStringResource
    let glyph: String
    let size: CGFloat
    var weight: Font.Weight = .medium
    let color: Color

    var body: some View {
        Label {
            Text(text)
        } icon: {
            Image(systemName: glyph)
        }
        .labelStyle(.titleAndIcon)
        .font(.booth(size, weight: weight))
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// The night's list, from a tap on the constellation: every song played, each led by its star (Now's
/// ringed, last), and Back to Here on each one before it, which goes back as far as that.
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
                BoothCloseButton { dismiss() }
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(played.enumerated()), id: \.offset) { index, step in
                        row(index: index, count: played.count, songID: step.songID)
                    }
                }
            }
            // A short night sits at the top; a long one opens on its end (Now).
            .defaultScrollAnchor(.top, for: .alignment)
            .defaultScrollAnchor(.bottom, for: .initialOffset)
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
        return HStack(alignment: .firstTextBaseline, spacing: 12) {
            BoothGutterRow(
                star: BoothStar(key: song?.effectiveKey, diameter: metrics.star(isNow ? 9 : 7), ringed: isNow),
                gutter: metrics.gutter, lineSize: metrics.reason
            ) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: song?.display.title ?? "")
                        .font(.booth(metrics.reason, weight: isNow ? .bold : .semibold))
                        .foregroundStyle(Color.boothInk)
                        .lineLimit(1)
                    Text(verbatim: song?.display.artists ?? "")
                        .font(.booth((metrics.reason * 0.85).rounded()))
                        .foregroundStyle(Color.boothInk2)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(.boothSpokenStar(song?.display.title ?? "", index + 1, count)))
            BoothKeyCode(key: song?.effectiveKey, size: (metrics.reason * 0.9).rounded(), songID: song?.id)
            if !isNow {
                Button {
                    booth.back(to: index)
                    dismiss()
                } label: {
                    Text(.boothBackHere)
                        .font(.booth((metrics.reason * 0.9).rounded(), weight: .semibold))
                        .foregroundStyle(Color.boothInk2)
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .fixedSize()
            }
        }
        .frame(minHeight: 60)
    }
}
