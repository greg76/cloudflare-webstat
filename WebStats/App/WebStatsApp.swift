import SwiftUI
import WidgetKit

@main
struct WebStatsApp: App {
    var body: some Scene {
        WindowGroup("Web Stats") {
            SettingsView()
        }
        .windowResizability(.contentSize)
    }
}

@MainActor
final class SettingsModel: ObservableObject {
    @Published var hostname = ""
    @Published var accountID = ""
    @Published var token = ""
    @Published var snapshot: StatsSnapshot?
    @Published var message = "Enter your Cloudflare account details."
    @Published var isRefreshing = false

    func load() async {
        do {

            let credentials = try SharedStore.credentials()
            hostname = credentials.hostname
            accountID = credentials.accountID
            token = credentials.token
            await refresh()
        } catch {
            message = error.localizedDescription
        }
    }

    func saveAndRefresh() async {
        do {
            let credentials = try Credentials(hostname: hostname, accountID: accountID, token: token).validated()
            try SharedStore.saveCredentials(credentials)
            hostname = credentials.hostname
            accountID = credentials.accountID
            token = credentials.token
            snapshot = SharedStore.cachedSnapshot(for: credentials)
            WidgetCenter.shared.reloadAllTimelines()
            await refresh()
        } catch {
            message = error.localizedDescription
        }
    }

    func refresh() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer {
            isRefreshing = false
            WidgetCenter.shared.reloadAllTimelines()
        }
        do {
            let credentials = try SharedStore.credentials()
            snapshot = SharedStore.cachedSnapshot(for: credentials)
            message = "Fetching visits…"
            let result = try await CloudflareClient().fetch(credentials)
            try SharedStore.saveSnapshot(result)
            snapshot = result
            message = "Updated \(result.fetchedAt.formatted(date: .abbreviated, time: .shortened))."
        } catch {
            message = error.localizedDescription
        }
    }
}

private enum PreviewDimensions {
    static let smallWidth: CGFloat = 170
    static let mediumWidth: CGFloat = 360
    static let height: CGFloat = 170
    static let padding: CGFloat = 16
}

struct SettingsView: View {
    @StateObject private var model = SettingsModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Web Stats").font(.largeTitle.bold())
                Text("Cloudflare visits, at a glance.").foregroundStyle(.secondary)
            }
            Form {
                TextField("Account ID", text: $model.accountID)
                SecureField("API token", text: $model.token)
                TextField("Hostname (optional)", text: $model.hostname)
            }
            .disabled(model.isRefreshing)
            Text("Leave hostname empty for all sites in this account. Use a token with Account Analytics Read permission. Settings, including the token, are stored locally without encryption.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                if model.isRefreshing { ProgressView().controlSize(.small) }
                Button("Refresh") { Task { await model.refresh() } }
                    .disabled(model.isRefreshing)
                Button("Save and refresh") { Task { await model.saveAndRefresh() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isRefreshing)
            }
            Text(model.message).font(.callout).textSelection(.enabled)
            Divider()
            HStack(alignment: .top, spacing: 16) {
                preview(.small, width: PreviewDimensions.smallWidth)
                VStack(spacing: 12) {
                    preview(.mediumCountries, width: PreviewDimensions.mediumWidth)
                    preview(.mediumPages, width: PreviewDimensions.mediumWidth)
                }
            }
            Text(model.snapshot == nil ? "Sample data shown above. Refresh successfully to show your visits." : "Your latest visits are shown above.")
                .font(.caption).foregroundStyle(.secondary)
            Text("Add Web Stats from Edit Widgets on your desktop. The daily chart uses UTC and includes today’s partial count.")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(24)
        .frame(width: 610)
        .task { await model.load() }
    }

    private func preview(_ layout: CardLayout, width: CGFloat) -> some View {
        StatsCard(snapshot: model.snapshot ?? .sample, layout: layout, state: .current)
            .padding(PreviewDimensions.padding)
            .frame(width: width, height: PreviewDimensions.height)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 20))
    }
}
