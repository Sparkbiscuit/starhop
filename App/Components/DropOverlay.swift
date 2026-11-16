import SwiftUI

/// What the window shows while a file is dragged over it (docs/design/m0-screens.md, Import): a 30% black
/// scrim and a rounded rect (radius 24, inset 16) with a 2pt dashed gold stroke, and the arrow and "Drop to
/// import" on a small night panel, so they read over the light Library too. It never takes a touch.
struct DropOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.3)
                .ignoresSafeArea()
            // Inside the safe area, so the line never crosses the status bar.
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(Color.starGold, style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
                .padding(16)
            VStack(spacing: 12) {
                Image(systemName: "square.and.arrow.down")
                    .font(.system(size: 40, weight: .medium))
                    .foregroundStyle(.starGold)
                Text(.dropTitle)
                    .font(.headline)
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
            .background(Color.surface2, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.hairline))
            .environment(\.colorScheme, .dark)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .transition(.opacity)
    }
}

#if DEBUG
#Preview("Dark") {
    ZStack {
        Color.nightNavy
        DropOverlay()
    }
    .frame(width: 600, height: 400)
    .preferredColorScheme(.dark)
}

#Preview("Light") {
    ZStack {
        Color.nightNavy
        DropOverlay()
    }
    .frame(width: 600, height: 400)
    .preferredColorScheme(.light)
}
#endif
