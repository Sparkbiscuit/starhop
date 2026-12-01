import SwiftUI

/// The app's icon as a tile (docs/design/about-icon). It's the full-bleed rendition `ictool` made from AppIcon.icon:
/// the iOS tile on iPhone and iPad, the Mac's own on the Mac, with their own corners and no shadow, border or glow
/// of ours. It's the brand where Starhop introduces itself: About, the plans sheet, and the Map before there's a
/// library. It replaced the three-star hop there (Nick, 2026-12-01: "a relic"). Still, and decorative to VoiceOver,
/// since the words beside it speak. The files are 80 pt, so it's drawn at 80 or less.
struct AppIconTile: View {
    let size: CGFloat

    var body: some View {
        Image(.aboutIcon)
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
