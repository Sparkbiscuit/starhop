import SwiftUI

/// Energy, 1 to 10, as ten rising bars with that many filled (the web's meter). Spoken "Energy 6 of 10",
/// or "Energy unknown" with every bar empty.
struct EnergyMeter: View {
    let value: Int?

    init(_ value: Int?) {
        self.value = value
    }

    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 14
    @ScaledMetric(relativeTo: .caption) private var barWidth: CGFloat = 3

    private var filled: Int {
        min(max(value ?? 0, 0), 10)
    }

    var body: some View {
        // The bars are built in a @Sendable closure from plain values, not one that reads `self`: SwiftUI can
        // lay a row out on its async render thread mid-animation, where a main-actor closure's isolation
        // check traps (as `Flames` did on the set page at the largest text sizes).
        let filled = filled, barWidth = barWidth, height = height
        HStack(alignment: .bottom, spacing: barWidth * 0.67) {
            ForEach(0..<10, id: \.self) { @Sendable index in
                RoundedRectangle(cornerRadius: barWidth / 2, style: .continuous)
                    .fill(index < filled ? AnyShapeStyle(.primary) : AnyShapeStyle(Color.ink3.opacity(0.45)))
                    .frame(width: barWidth, height: height * (0.3 + 0.7 * Double(index) / 9))
            }
        }
        .frame(height: height, alignment: .bottom)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: Self.accessibilityLabel(value)))
    }

    static func accessibilityLabel(_ value: Int?) -> String {
        guard let value else { return String(localized: .energyUnknown) }
        return String(localized: .energySpoken(value))
    }
}

#if DEBUG
private struct EnergyMeterGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            EnergyMeter(3)
            EnergyMeter(7)
            EnergyMeter(10)
            EnergyMeter(nil)
        }
        .padding(20)
        .background(Color.nightNavy)
    }
}

#Preview("Dark") {
    EnergyMeterGallery().preferredColorScheme(.dark)
}

#Preview("Light") {
    EnergyMeterGallery().preferredColorScheme(.light)
}
#endif
