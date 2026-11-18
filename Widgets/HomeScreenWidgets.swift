import SwiftUI
import WidgetKit

/// The Home Screen widgets (docs/design/widgets.md), on iPhone, iPad and the Mac's desktop: doors into the
/// app, never data. With no App Group the extension knows nothing of the library, so nothing here pretends
/// to; each widget is the same always, one entry kept.
///
/// - Small, Jot a Transition: the gold circle and the words, opening `starhop://jot`.
/// - Medium, Starhop: Jot on the left, the same as the small one; Booth and the Star Map on the right,
///   opening `starhop://booth` and `starhop://map`.
///
/// Night navy in every appearance, as the app is. Jot's circle is each widget's one gold fill, since Jot is
/// the primary action (docs/design/art-bar.md, rule 5); the rows' glyphs are white, as nothing here is the
/// current place. Tinted and clear, the circle takes the person's tint with the glyph cut out of it, and the
/// rows' fills give way to the system's.
struct JotHomeScreenWidget: Widget {
    static let kind = "com.christoforakis.starhop.jot.homeScreen"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: FixedTimeline()) { _ in
            JotDoor()
                .accessibilityElement(children: .combine)
                .widgetURL(StarhopLink.jot.url)
                .modifier(NightGround())
        }
        .configurationDisplayName(LocalizedStringResource("jot.title"))
        .description(LocalizedStringResource("widget.jot.description"))
        .supportedFamilies([.systemSmall])
    }
}

struct StarhopHomeScreenWidget: Widget {
    static let kind = "com.christoforakis.starhop.homeScreen"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: FixedTimeline()) { _ in
            StarhopDoorsView()
                .modifier(NightGround())
        }
        .configurationDisplayName(LocalizedStringResource("app.name"))
        .description(LocalizedStringResource("widget.home.description"))
        .supportedFamilies([.systemMedium])
    }
}

/// The medium widget: Jot's half, then Booth and the Star Map, two rows of equal height 8pt apart.
private struct StarhopDoorsView: View {
    var body: some View {
        HStack(spacing: 16) {
            Link(destination: StarhopLink.jot.url) {
                JotDoor()
            }
            VStack(spacing: 8) {
                DoorRow(title: LocalizedStringResource("booth.title"), link: .booth) {
                    Image(systemName: "headphones")
                        .font(DoorType.rowGlyph)
                }
                DoorRow(title: LocalizedStringResource("section.map"), link: .map) {
                    Image(.hop)
                        .resizable()
                        .scaledToFit()
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// Jot a Transition: the gold circle at the top, the words at the bottom, both leading.
private struct JotDoor: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            JotBadge()
            Spacer(minLength: 0)
            Text(LocalizedStringResource("jot.title"))
                .font(DoorType.jotTitle)
                .foregroundStyle(.primary)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// The 44pt circle with the compose glyph: `goldInk` on `starGold` in full colour, never white on gold
/// (rule 6). Tinted and clear, the circle is the accent and the glyph a hole in it.
private struct JotBadge: View {
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        badge
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var badge: some View {
        if renderingMode == .fullColor {
            Circle()
                .fill(Color.starGold)
                .overlay {
                    glyph.foregroundStyle(Color.goldInk)
                }
        } else {
            Circle()
                .fill(.white)
                .overlay {
                    glyph.blendMode(.destinationOut)
                }
                .compositingGroup()
                .widgetAccentable()
        }
    }

    private var glyph: some View {
        Image(systemName: "square.and.pencil")
            .font(.system(size: 20, weight: .semibold))
    }
}

/// One of the medium widget's right-hand doors: a glyph in a fixed column, so the two titles share an
/// edge, then the title on one line. `surface1` with a hairline, 14pt corners, in full colour.
private struct DoorRow<Glyph: View>: View {
    let title: LocalizedStringResource
    let link: StarhopLink
    @ViewBuilder var glyph: Glyph

    @Environment(\.widgetRenderingMode) private var renderingMode

    private static var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
    }

    var body: some View {
        Link(destination: link.url) {
            HStack(spacing: 10) {
                glyph
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Text(title)
                    .font(DoorType.rowTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.primary)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background {
                if renderingMode == .fullColor {
                    Self.shape
                        .fill(Color.surface1)
                        .overlay { Self.shape.strokeBorder(Color.hairline, lineWidth: 1) }
                } else {
                    Self.shape.fill(.fill.tertiary)
                }
            }
        }
    }
}

/// The widgets' type, from the art director's sizes: text styles on iPhone and iPad, so the words follow
/// the person's text size as far as the system lets a widget's; the same sizes in points on the Mac, whose
/// text styles run smaller. Glyphs stay put, so the circle and the glyph column never grow.
private enum DoorType {
    #if os(macOS)
    static let jotTitle = Font.system(size: 17, weight: .semibold)
    static let rowTitle = Font.system(size: 15, weight: .semibold)
    #else
    static let jotTitle = Font.headline
    static let rowTitle = Font.subheadline.weight(.semibold)
    #endif
    static let rowGlyph = Font.system(size: 17)
}

/// The night behind every door, in every appearance: the app is dark always, so its tokens are read in
/// their dark values here too, light Home Screen or not. The system draws the container background outside
/// the content's environment (on a light Home Screen it came out in `nightNavy`'s light value, under white
/// words), so the background's colour is resolved dark here.
private struct NightGround: ViewModifier {
    func body(content: Content) -> some View {
        var dark = EnvironmentValues()
        dark.colorScheme = .dark
        let night = Color(Color.nightNavy.resolve(in: dark))
        return content
            .environment(\.colorScheme, .dark)
            .containerBackground(for: .widget) {
                night
            }
    }
}
