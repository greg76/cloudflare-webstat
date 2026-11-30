import Charts
import SwiftUI

enum CardLayout {
    case small
    case mediumCountries
    case mediumPages
}

enum CardState {
    case current
    case stale
    case failed
}

struct StatsCard: View {
    let snapshot: StatsSnapshot?
    let layout: CardLayout
    let state: CardState

    var body: some View {
        if let snapshot {
            HStack(spacing: 18) {
                VisitsSummary(snapshot: snapshot, state: state)
                    .frame(maxWidth: .infinity)
                switch layout {
                case .small:
                    EmptyView()
                case .mediumCountries:
                    Divider()
                    VisitsList(title: "Top countries", rows: snapshot.countries.prefix(StatsSettings.topCountries),
                               label: { $0.displayName }, visits: \.visits, truncation: .tail)
                case .mediumPages:
                    Divider()
                    VisitsList(title: "Top pages", rows: snapshot.pages?.prefix(StatsSettings.topPages),
                               label: { page in
                                   let path = page.path.isEmpty ? "/" : page.path
                                   return snapshot.hostname.isEmpty ? page.hostname + path : path
                               }, visits: \.visits, truncation: .middle)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: "chart.xyaxis.line")
                    .font(.title2)
                    .foregroundStyle(.teal)
                Text("Web Stats").font(.headline)
                Text("Unable to load visits. Open the app to check settings and retry.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

private struct VisitsSummary: View {
    let snapshot: StatsSnapshot
    let state: CardState

    private var updatedTimestamp: String {
        let date = snapshot.fetchedAt.formatted(date: .numeric, time: .omitted)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: ","))
        let time = snapshot.fetchedAt.formatted(date: .omitted, time: .shortened)
        return "Updated \(date) \(time)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(snapshot.hostname.isEmpty ? "All sites" : snapshot.hostname)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Text(snapshot.totalVisits, format: .number)
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .contentTransition(.numericText())
            Text("Visits · last 7 days")
                .font(.caption)
                .foregroundStyle(.secondary)
            DailyVisitsChart(daily: snapshot.daily)
                .frame(maxHeight: .infinity)
                .padding(.top, 5)
            HStack {
                Text(updatedTimestamp)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 2)
                if state == .stale {
                    Image(systemName: "clock.badge.exclamationmark")
                        .accessibilityLabel("Refresh failed; showing cached visits")
                }
            }
            .font(.system(size: 9))
            .foregroundStyle(.secondary)
            .help("Data fetched \(snapshot.fetchedAt.formatted()). The chart shows daily visits in UTC and includes today's partial count. The total covers exactly the previous 168 hours.")
        }
        .accessibilityElement(children: .contain)
    }
}

struct DailyVisitsChart: View {
    let daily: [DailyVisits]

    var body: some View {
        Chart(daily) { day in
            AreaMark(x: .value("Date (UTC)", day.date), y: .value("Visits", day.visits))
                .foregroundStyle(LinearGradient(colors: [.teal.opacity(0.2), .teal.opacity(0.01)], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("Date (UTC)", day.date), y: .value("Visits", day.visits))
                .foregroundStyle(.teal)
                .lineStyle(StrokeStyle(lineWidth: 2))
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: .automatic(includesZero: true))
        .accessibilityLabel("Daily visits in UTC, including the partial current day")
    }
}

private struct VisitsList<Row: Identifiable>: View {
    let title: String
    let rows: ArraySlice<Row>?
    let label: (Row) -> String
    let visits: KeyPath<Row, Int>
    let truncation: Text.TruncationMode

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption)
                .fontWeight(.semibold)
            if let rows, !rows.isEmpty {
                ForEach(rows) { row in
                    HStack(spacing: 6) {
                        Text(label(row))
                            .lineLimit(1)
                            .truncationMode(truncation)
                        Spacer(minLength: 0)
                        Text(row[keyPath: visits], format: .number)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .layoutPriority(1)
                    }
                    .font(.system(size: 11))
                    .accessibilityElement(children: .combine)
                }
            } else {
                Text(rows == nil ? "Waiting for page data" : "No visits yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
