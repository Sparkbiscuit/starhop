import SwiftUI

#if os(macOS)
/// The Mac's segmented control in the night's own colours. The system's draws its selected segment in the
/// person's accent colour, system blue for most, since macOS applies an app's accent only under Multicolor
/// (night audit 2026-11-18, the Mac, 1). This one draws as the iPad's does: a `surface2` track, the chosen
/// segment in `surface3` with `ink` words, the others in `ink2`. A click picks; each segment is a button,
/// selected or not, to VoiceOver.
///
/// `glass` is the toolbar's: a glass capsule like the bar's other items, with the chosen segment a capsule
/// the same distance in all round, so the two curves are concentric. Its toolbar item hides the bar's own
/// shared glass, which had put a capsule around the rounded rectangles (Nick, 2026-11-29: "looks weird
/// broken"). Elsewhere (a sheet, the inspector) the track is `surface2` with a hairline, a capsule too, the
/// chosen segment a `surface3` capsule in it (2026-11-29: rounded rectangles until then, beside the system's
/// capsule controls).
struct NightSegmented<Value: Hashable>: View {
    let options: [(value: Value, title: Text)]
    @Binding var selection: Value
    /// What VoiceOver calls the whole control.
    let label: Text
    var glass = false

    /// A touchscreen MacBook: each segment is a finger's height, the control 44pt with its track.
    @Environment(\.isTouchScreen) private var isTouchScreen

    /// In glass, 28 and 4 round it: 36pt, the height of the bar's other glass.
    private var height: CGFloat { isTouchScreen ? 40 : (glass ? 28 : 24) }
    private var inset: CGFloat { glass && !isTouchScreen ? 4 : 2 }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let isOn = option.value == selection
                Button {
                    guard !isOn else { return }
                    withAnimation(Motion.standard.current) { selection = option.value }
                } label: {
                    option.title
                        .font(.callout.weight(isOn ? .semibold : .regular))
                        .foregroundStyle(isOn ? Color.ink1 : Color.ink2)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .frame(minWidth: 44, minHeight: height)
                        .background {
                            if isOn {
                                if glass {
                                    // Lighter than the glass under it, as the system's chosen segment is:
                                    // surface3 read darker than the glass, the choice sunk in.
                                    Capsule().fill(Color.ink1.opacity(0.14))
                                } else {
                                    Capsule().fill(Color.surface3)
                                }
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(inset)
        .modifier(NightSegmentedTrack(glass: glass))
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// The track: glass in a capsule in the toolbar, else a `surface2` capsule with a hairline, concentric with the
/// chosen segment's capsule.
private struct NightSegmentedTrack: ViewModifier {
    let glass: Bool

    func body(content: Content) -> some View {
        if glass {
            content
                .glassEffect(.regular, in: Capsule())
        } else {
            content
                .background(Color.surface2, in: Capsule())
                .overlay {
                    Capsule().strokeBorder(Color.hairline)
                }
        }
    }
}
#endif
