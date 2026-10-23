import Foundation


enum SharedStore {
    private static func setting(_ key: String) throws -> String {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
              !value.isEmpty, !value.contains("$("), value.hasPrefix("/") else {
            throw StatsError.message("The settings or cache path is missing. Rebuild the app with make build.")
        }
        return value
    }

    private static let directoryPermissions = 0o700
    private static let filePermissions = 0o600
    private static let configurationFilename = "settings.plist"


    private static func configurationURL() throws -> URL {
        URL(fileURLWithPath: try setting("WebStatsConfigurationDirectory"), isDirectory: true)
            .appendingPathComponent(configurationFilename)
    }

    private static func prepareDirectory(_ url: URL) throws {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: directoryPermissions])
        try FileManager.default.setAttributes([.posixPermissions: directoryPermissions], ofItemAtPath: url.path)
    }

    private static func write(_ data: Data, to url: URL) throws {
        try prepareDirectory(url.deletingLastPathComponent())
        // Atomic replacement prevents the widget reading a partly written file.
        try data.write(to: url, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: filePermissions], ofItemAtPath: url.path)
    }

    static func saveCredentials(_ credentials: Credentials) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .xml
        try write(encoder.encode(credentials.validated()), to: configurationURL())
    }


    static func credentials() throws -> Credentials {
        let url = try configurationURL()
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw StatsError.message("Open Web Stats and save your account ID and API token.")
        }
        return try PropertyListDecoder().decode(Credentials.self, from: Data(contentsOf: url)).validated()
    }

    private static func cacheURL() throws -> URL {
        let directory = URL(fileURLWithPath: try setting("WebStatsCacheDirectory"), isDirectory: true)
        return directory.appendingPathComponent("stats.json")
    }

    static func cachedSnapshot(for credentials: Credentials) -> StatsSnapshot? {
        guard let url = try? cacheURL(), let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(StatsSnapshot.self, from: data),
              snapshot.matches(credentials) else { return nil }
        return snapshot
    }

    static func saveSnapshot(_ snapshot: StatsSnapshot) throws {
        let url = try cacheURL()
        let data = try JSONEncoder().encode(snapshot)
        try write(data, to: url)
    }
}
