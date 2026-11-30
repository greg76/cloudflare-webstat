import SwiftUI
import WidgetKit
import OSLog

private let widgetLogger = Logger(subsystem: "com.greg.webstat.widget", category: "timeline")

struct StatsEntry: TimelineEntry {
    let date: Date
    let snapshot: StatsSnapshot?
    let state: CardState
}

struct StatsProvider: TimelineProvider {
    var requiresPages = false

    func placeholder(in context: Context) -> StatsEntry {
        StatsEntry(date: Date(), snapshot: .sample, state: .current)
    }

    func getSnapshot(in context: Context, completion: @escaping (StatsEntry) -> Void) {
        widgetLogger.notice("Snapshot requested")
        if context.isPreview {
            completion(placeholder(in: context))
            return
        }
        do {
            let credentials = try SharedStore.credentials()
            let cached = SharedStore.cachedSnapshot(for: credentials)
            completion(StatsEntry(date: Date(), snapshot: cached, state: cached == nil ? .failed : .current))
        } catch {
            widgetLogger.error("Cannot load widget snapshot: \(error.localizedDescription, privacy: .public)")
            completion(StatsEntry(date: Date(), snapshot: nil, state: .failed))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StatsEntry>) -> Void) {
        widgetLogger.notice("Timeline requested")
        Task {
            let entry: StatsEntry
            do {
                let credentials = try SharedStore.credentials()
                entry = await refresh(credentials)
            } catch {
                widgetLogger.error("Cannot read widget credentials: \(error.localizedDescription, privacy: .public)")
                entry = StatsEntry(date: Date(), snapshot: nil, state: .failed)
            }
            let nextRefresh = Date().addingTimeInterval(StatsSettings.refreshInterval)
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    private func refresh(_ credentials: Credentials) async -> StatsEntry {
        let cached = SharedStore.cachedSnapshot(for: credentials)
        // Reuse a recent snapshot if it includes the data this widget needs.
        if let cached, (!requiresPages || cached.pages != nil),
           Date().timeIntervalSince(cached.fetchedAt) < StatsSettings.refreshInterval {
            widgetLogger.notice("Using recent cached statistics")
            return StatsEntry(date: Date(), snapshot: cached, state: .current)
        }
        do {
            let snapshot = try await CloudflareClient().fetch(credentials)
            try SharedStore.saveSnapshot(snapshot)
            widgetLogger.notice("Cloudflare refresh succeeded")
            return StatsEntry(date: Date(), snapshot: snapshot, state: .current)
        } catch {
            widgetLogger.error("Widget refresh failed: \(error.localizedDescription, privacy: .public)")
            return StatsEntry(date: Date(), snapshot: cached, state: cached == nil ? .failed : .stale)
        }
    }
}

struct WidgetCard: View {
    @Environment(\.widgetFamily) private var family
    let entry: StatsEntry
    let mediumLayout: CardLayout

    var body: some View {
        StatsCard(snapshot: entry.snapshot, layout: family == .systemMedium ? mediumLayout : .small, state: entry.state)
            .containerBackground(.background, for: .widget)
    }
}

@main
struct WebStatsWidgetBundle: WidgetBundle {
    var body: some Widget {
        WebStatsWidget()
        TopPagesWidget()
    }
}

struct WebStatsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: StatsSettings.widgetKind, provider: StatsProvider()) { entry in
            WidgetCard(entry: entry, mediumLayout: .mediumCountries)
        }
        .configurationDisplayName("Web Stats")
        .description("Visits over the last seven days, daily trends, and your top countries.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct TopPagesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: StatsSettings.pagesWidgetKind, provider: StatsProvider(requiresPages: true)) { entry in
            WidgetCard(entry: entry, mediumLayout: .mediumPages)
        }
        .configurationDisplayName("Web Stats: Top Pages")
        .description("Visits over the last seven days, daily trends, and your five most visited pages.")
        .supportedFamilies([.systemMedium])
    }
}
