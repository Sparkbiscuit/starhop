import SwiftUI

/// A rating as that many gold flames, read-only, as the web shows a saved transition's. Nothing for 0.
/// Spoken "Rated 3 of 5".
struct Flames: View {
    let rating: Int

    init(_ rating: Int) {
        self.rating = min(max(rating, 0), 5)
    }

    @ScaledMetric(relativeTo: .caption) private var size: CGFloat = 11

    var body: some View {
        if rating > 0 {
            HStack(spacing: 1) {
                ForEach(0..<rating, id: \.self) { _ in
                    Image(systemName: "flame.fill")
                }
            }
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(.starGold)
            .accessibilityElement()
            .accessibilityLabel(Text(.ratingSpoken(rating)))
        }
    }
}

#if DEBUG
private struct FlamesGallery: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(0...5, id: \.self) { Flames($0) }
        }
        .padding(20)
        .background(Color.nightNavy)
    }
}

#Preview("Dark") {
    FlamesGallery().preferredColorScheme(.dark)
}

#Preview("Light") {
    FlamesGallery().preferredColorScheme(.light)
}
#endif
