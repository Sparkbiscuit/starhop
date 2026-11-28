import SwiftUI

#if os(macOS)
/// The Mac's segmented control in the night's own colours. The system's draws its selected segment in the
/// person's accent colour, system blue for most, since macOS applies an app's accent only under Multicolor
/// (night audit 2026-11-18, the Mac, 1). This one draws as the iPad's does: a `surface2` track, the chosen
/// segment in `surface3` with `ink` words, the others in `ink2`. A click picks; each segment is a button,
/// selected or not, to VoiceOver.
struct NightSegmented<Value: Hashable>: View {
    let options: [(value: Value, title: Text)]
    @Binding var selection: Value
    /// What VoiceOver calls the whole control.
    let label: Text

    /// A touchscreen MacBook: each segment is a finger's height, the control 44pt with its track.
    @Environment(\.isTouchScreen) private var isTouchScreen

    private var height: CGFloat { isTouchScreen ? 40 : 24 }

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
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.surface3)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(2)
        .background(Color.surface2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.hairline)
        }
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
#endif
