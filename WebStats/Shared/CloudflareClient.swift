import Foundation

struct CloudflareClient {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    private static let endpoint = URL(string: "https://api.cloudflare.com/client/v4/graphql")!
    // Filtering happens before grouping, so the rolling total includes partial UTC days.
    private static let query = """
    query($account: string!, $host: string!, $start: Time!, $end: Time!, $rollingStart: Time!, $now: Time!, $dailyLimit: uint64!, $hourlyLimit: uint64!, $countryLimit: uint64!, $pageLimit: uint64!) {
      viewer {
        accounts(filter: {accountTag: $account}) {
          daily: rumPageloadEventsAdaptiveGroups(
            filter: {requestHost: $host, datetime_geq: $start, datetime_lt: $end}
            limit: $dailyLimit
            orderBy: [date_ASC]
          ) {
            dimensions { date }
            sum { visits }
          }
          rolling: rumPageloadEventsAdaptiveGroups(
            filter: {requestHost: $host, datetime_geq: $rollingStart, datetime_lt: $now}
            limit: $hourlyLimit
          ) {
            dimensions { datetimeHour }
            sum { visits }
          }
          countries: rumPageloadEventsAdaptiveGroups(
            filter: {requestHost: $host, datetime_geq: $rollingStart, datetime_lt: $now}
            limit: $countryLimit
            orderBy: [sum_visits_DESC]
          ) {
            dimensions { countryName }
            sum { visits }
          }
          pages: rumPageloadEventsAdaptiveGroups(
            filter: {requestHost: $host, datetime_geq: $rollingStart, datetime_lt: $now}
            limit: $pageLimit
            orderBy: [sum_visits_DESC]
          ) {
            dimensions { requestHost requestPath }
            sum { visits }
          }
        }
      }
    }
    """

    func fetch(_ credentials: Credentials, now: Date = Date()) async throws -> StatsSnapshot {
        let credentials = try credentials.validated()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -StatsSettings.days, to: today)!
        let end = calendar.date(byAdding: .day, value: 1, to: today)!
        let rollingStart = now.addingTimeInterval(-TimeInterval(StatsSettings.rollingHours) * 60 * 60)
        let formatter = ISO8601DateFormatter()
        var variables: [String: Any] = [
            "account": credentials.accountID,
            "host": credentials.hostname,
            "start": formatter.string(from: start),
            "end": formatter.string(from: end),
            "rollingStart": formatter.string(from: rollingStart),
            "now": formatter.string(from: now),
            "dailyLimit": StatsSettings.days + 1,
            // A rolling window includes partial hours at both ends.
            "hourlyLimit": StatsSettings.rollingHours + 1,
            "countryLimit": StatsSettings.topCountries,
            "pageLimit": StatsSettings.topPages
        ]
        var request = URLRequest(url: Self.endpoint, timeoutInterval: StatsSettings.requestTimeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(credentials.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let query: String
        if credentials.hostname.isEmpty {
            variables.removeValue(forKey: "host")
            query = Self.query.replacingOccurrences(of: "$host: string!, ", with: "")
                .replacingOccurrences(of: "requestHost: $host, ", with: "")
        } else {
            query = Self.query
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: ["query": query, "variables": variables])
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw StatsError.message("Cloudflare request failed (HTTP \(status)).")
        }
        let result = try JSONDecoder().decode(GraphQLResponse.self, from: data)
        if let errors = result.errors, !errors.isEmpty {
            throw StatsError.message(errors.map(\.message).joined(separator: "\n"))
        }
        guard let account = result.data?.viewer.accounts.first else {
            throw StatsError.message("No account returned. Check the account ID and token permissions.")
        }
        let counts = Dictionary(account.daily.compactMap { row -> (String, Int)? in
            guard let date = row.dimensions?.date else { return nil }
            return (date, row.sum.visits)
        }, uniquingKeysWith: +)
        let daily = (0...StatsSettings.days).map { offset in
            let date = calendar.date(byAdding: .day, value: offset, to: start)!
            let key = String(formatter.string(from: date).prefix(10))
            return DailyVisits(date: date, visits: counts[key, default: 0])
        }
        let totalVisits = account.rolling.reduce(0) { $0 + $1.sum.visits }
        guard totalVisits != 0 || !account.countries.contains(where: { $0.sum.visits > 0 }) else {
            throw StatsError.message("Cloudflare returned zero total visits alongside nonzero country counts. Refresh again.")
        }
        return StatsSnapshot(
            hostname: credentials.hostname,
            accountID: credentials.accountID,
            fetchedAt: now,
            totalVisits: totalVisits,
            daily: daily,
            countries: account.countries.map {
                let name = $0.dimensions?.countryName ?? ""
                return CountryVisits(country: name.isEmpty ? "Unknown" : name, visits: $0.sum.visits)
            },
            pages: account.pages.compactMap { row in
                guard row.sum.visits > 0, let path = row.dimensions?.requestPath else { return nil }
                return PageVisits(hostname: row.dimensions?.requestHost ?? "", path: path, visits: row.sum.visits)
            }
        )
    }
}

private struct GraphQLResponse: Decodable {
    let data: DataResult?
    let errors: [APIError]?

    struct APIError: Decodable { let message: String }
    struct DataResult: Decodable { let viewer: Viewer }
    struct Viewer: Decodable { let accounts: [Account] }
    struct Account: Decodable {
        let daily: [Row]
        let rolling: [Row]
        let countries: [Row]
        let pages: [Row]
    }
    struct Row: Decodable {
        let dimensions: Dimensions?
        let sum: Sum
    }
    struct Dimensions: Decodable {
        let date: String?
        let countryName: String?
        let requestHost: String?
        let requestPath: String?
    }
    struct Sum: Decodable { let visits: Int }
}
