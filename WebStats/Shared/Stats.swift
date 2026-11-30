import Foundation

enum StatsSettings {
    static let days = 7
    static let rollingHours = days * 24
    static let topCountries = 5
    static let topPages = 5
    static let refreshInterval: TimeInterval = 30 * 60
    static let requestTimeout: TimeInterval = 30
    static let widgetKind = "WebStatsVisits"
    static let pagesWidgetKind = "WebStatsTopPages"
    static let sampleHostname = "greg76.github.io"
}

struct Credentials: Codable, Equatable, Sendable {
    var hostname: String
    var accountID: String
    var token: String

    func validated() throws -> Credentials {
        let value = Credentials(
            hostname: hostname.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            accountID: accountID.trimmingCharacters(in: .whitespacesAndNewlines),
            token: token.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        guard !value.hostname.contains("/"),
              !value.hostname.contains(":"), !value.hostname.contains(where: { $0.isWhitespace }) else {
            throw StatsError.message("Enter a hostname, for example greg76.github.io, without https:// or a path.")
        }
        guard value.accountID.count == 32, value.accountID.allSatisfy({ $0.isHexDigit }) else {
            throw StatsError.message("The Cloudflare account ID must contain 32 hexadecimal characters.")
        }
        guard !value.token.isEmpty else {
            throw StatsError.message("Enter a Cloudflare API token with Account Analytics Read permission.")
        }
        return value
    }
}

struct DailyVisits: Codable, Identifiable, Sendable {
    let date: Date
    let visits: Int
    var id: Date { date }
}

struct CountryVisits: Codable, Identifiable, Sendable {
    let country: String
    let visits: Int
    var id: String { country }

    var displayName: String {
        guard country.count == 2 else { return country }
        return Locale.current.localizedString(forRegionCode: country) ?? country
    }
}

struct PageVisits: Codable, Identifiable, Sendable {
    let hostname: String
    let path: String
    let visits: Int
    var id: String { hostname + path }
}

struct StatsSnapshot: Codable, Sendable {
    let hostname: String
    let accountID: String
    let fetchedAt: Date
    let totalVisits: Int
    let daily: [DailyVisits]
    let countries: [CountryVisits]
    // Older snapshots have no page breakdown until the next refresh.
    let pages: [PageVisits]?

    func matches(_ credentials: Credentials) -> Bool {
        hostname == credentials.hostname && accountID == credentials.accountID
    }

    static let sample: StatsSnapshot = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = calendar.startOfDay(for: Date())
        let counts = [12, 25, 18, 42, 31, 57, 48, 16]
        return StatsSnapshot(
            hostname: StatsSettings.sampleHostname,
            accountID: "preview",
            fetchedAt: Date(),
            totalVisits: 237,
            daily: counts.enumerated().map { offset, count in
                DailyVisits(date: calendar.date(byAdding: .day, value: offset - StatsSettings.days, to: today)!, visits: count)
            },
            countries: [
                CountryVisits(country: "CH", visits: 83),
                CountryVisits(country: "US", visits: 61),
                CountryVisits(country: "DE", visits: 42),
                CountryVisits(country: "FR", visits: 29),
                CountryVisits(country: "GB", visits: 14)
            ],
            pages: [
                PageVisits(hostname: StatsSettings.sampleHostname, path: "/", visits: 76),
                PageVisits(hostname: StatsSettings.sampleHostname, path: "/blog/", visits: 48),
                PageVisits(hostname: StatsSettings.sampleHostname, path: "/projects/", visits: 36),
                PageVisits(hostname: StatsSettings.sampleHostname, path: "/about/", visits: 21),
                PageVisits(hostname: StatsSettings.sampleHostname, path: "/contact/", visits: 12)
            ]
        )
    }()
}

enum StatsError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let message): message
        }
    }
}
