import SwiftUI

/// The scaffold's placeholder: the night sky, a star and the name. The real screens (Library, Song, Map,
/// Import) replace it in M0 step 4.
struct RootView: View {
    @ScaledMetric(relativeTo: .largeTitle) private var starSize = 64

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: starSize, weight: .medium))
                .foregroundStyle(.tint)
                .symbolRenderingMode(.hierarchical)
                .accessibilityHidden(true)
            Text(.placeholderTitle)
                .font(.largeTitle.bold())
                .foregroundStyle(.primary)
            Text(.placeholderMessage)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.nightNavy, ignoresSafeAreaEdges: .all)
        // The night sky reads as dark whatever the system appearance, so its text and tint do too.
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    RootView()
}
