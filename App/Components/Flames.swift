import SwiftUI

/// A rating as that many gold flames, read-only, as the web shows a saved transition's. Nothing for 0.
/// Spoken "Rated 3 of 5".
struct Flames: View {
    let rating: Int

    init(_ rating: Int) {
        self.rating = min(max(rating, 0), 5)
    }

    @ScaledMetric(relativeTo: .caption) private var size: CGFloat = 11

    /// Increased on a selected row in the accent colour (the Mac's lists), where gold on gold is 2.6:1: the
    /// flames go white, as `BPMText` and `KeyBadge` do.
    @Environment(\.backgroundProminence) private var prominence

    /// One flame. Nonisolated, not a closure inside `body`: SwiftUI can lay a row out on its async render
    /// thread mid-animation (a ViewThatFits at the largest text sizes on the set page), and a closure
    /// written in `body` is main-actor isolated, so its runtime isolation check trapped there (the M1 gate,
    /// GateShotVariants/testLargestTextSetPage, EXC_BREAKPOINT in dispatch_assert_queue_fail).
    private nonisolated static func flame(_: Int) -> Image {
        Image(systemName: "flame.fill")
    }

    var body: some View {
        if rating > 0 {
            HStack(spacing: 1) {
                ForEach(0..<rating, id: \.self, content: Self.flame)
            }
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(prominence == .increased ? AnyShapeStyle(.white) : AnyShapeStyle(Color.starGold))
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
