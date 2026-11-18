import WidgetKit

/// The timeline of a widget that never changes (the Lock Screen's Jot, the Home Screen's doors): one entry,
/// kept. With no App Group the extension reads nothing of the app's, so there's nothing to update.
struct FixedTimeline: TimelineProvider {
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
