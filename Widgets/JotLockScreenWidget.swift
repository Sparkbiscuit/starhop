#if os(iOS)
import SwiftUI
import WidgetKit

/// Jot a Transition on the Lock Screen (iPhone and iPad): a circle with the compose glyph, a rectangle that
/// says it, or a line above the clock. A tap unlocks and opens `starhop://jot`, which the app's windows
/// answer by opening Jot (`RootView`). The widget never changes, so its timeline is one entry, kept.
struct JotLockScreenWidget: Widget {
    static let kind = "com.christoforakis.starhop.jot.lockScreen"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: JotTimeline()) { _ in
            JotLockScreenView()
        }
        .configurationDisplayName(LocalizedStringResource("jot.title"))
        .description(LocalizedStringResource("jot.intentDescription"))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct JotTimeline: TimelineProvider {
    struct Entry: TimelineEntry {
        let date: Date
    }

    func placeholder(in context: Context) -> Entry {
        Entry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: .now)], policy: .never))
    }
}

struct JotLockScreenView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .widgetURL(StarhopLink.jot.url)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "square.and.pencil")
                .font(.system(size: 24, weight: .semibold))
                .widgetAccentable()
                .accessibilityLabel(Text(LocalizedStringResource("jot.title")))
                .containerBackground(for: .widget) {
                    AccessoryWidgetBackground()
                }
        case .accessoryInline:
            Label {
                Text(LocalizedStringResource("jot.title"))
            } icon: {
                Image(systemName: "square.and.pencil")
            }
            .containerBackground(for: .widget) { Color.clear }
        default:
            // The rectangle: the app's name small above, the action large, one line each.
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringResource("app.name"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Label {
                    Text(LocalizedStringResource("jot.title"))
                } icon: {
                    Image(systemName: "square.and.pencil")
                }
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .widgetAccentable()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .containerBackground(for: .widget) { Color.clear }
        }
    }
}
#endif
