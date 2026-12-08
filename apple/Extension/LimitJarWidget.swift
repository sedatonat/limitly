import AppIntents
import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot
    var look: Look = .auto
}

struct Provider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: .sample) }

    func snapshot(for configuration: LookIntent, in context: Context) async -> Entry {
        Entry(date: .now, snapshot: context.isPreview ? .sample : .load(), look: configuration.look)
    }

    func timeline(for configuration: LookIntent, in context: Context) async -> Timeline<Entry> {
        let now = Date()
        let snapshot = Snapshot.load()
        // Sıfırlanma anlarında da bir kare: eski yüzde ekranda kalmasın.
        let moments = [now] + snapshot.rows.compactMap(\.reset).filter { $0 > now }.sorted()
        let entries = moments.map { Entry(date: $0, snapshot: snapshot, look: configuration.look) }
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60)))
    }
}

struct EntryView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var system
    let entry: Entry

    private var scheme: ColorScheme {
        switch entry.look {
        case .auto: system
        case .light: .light
        case .dark: .dark
        }
    }

    var body: some View {
        content
            .environment(\.colorScheme, scheme)
            .containerBackground(for: .widget) {
                Palette.background.environment(\.colorScheme, scheme)
            }
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .systemSmall: SmallPil(snapshot: entry.snapshot, now: entry.date)
        #if os(iOS)
        case .accessoryRectangular: RectanglePil(snapshot: entry.snapshot, now: entry.date)
        case .accessoryCircular: CirclePil(snapshot: entry.snapshot, now: entry.date)
        case .accessoryInline:
            Text(tightest(entry.snapshot, entry.date).map { L("\($0.shortTitle) %\($0.remaining) kaldı", "\($0.shortTitle) \($0.remaining)% left") } ?? L("Limitly: veri yok", "Limitly: no data"))
        #endif
        default: MediumPil(snapshot: entry.snapshot, now: entry.date)
        }
    }
}

@main
struct LimitJarWidget: Widget {
    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline]
        #else
        [.systemSmall, .systemMedium]
        #endif
    }

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "LimitJarPil", intent: LookIntent.self, provider: Provider()) { entry in
            EntryView(entry: entry)
        }
        .configurationDisplayName("Limitly")
        .description(L("Ne kadar limit kaldığını ve ne zaman yenileneceğini gösterir.", "Shows how much limit is left and when it resets."))
        .supportedFamilies(families)
    }
}
