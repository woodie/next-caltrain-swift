import Foundation

/// Caltrain's current train alerts, fetched at most every 2 minutes; none if the feed can't be read.
@MainActor
final class AlertFeed: ObservableObject {
    static let refreshInterval: TimeInterval = 2 * 60

    @Published private(set) var alerts: [ServiceAlert] = []
    private var lastFetch: Date?
    private let session: any ScheduleHTTPClient

    init(session: any ScheduleHTTPClient = URLSession.shared) {
        self.session = session
    }

    func refreshIfDue(now: Date = Date()) async {
        if let lastFetch, now.timeIntervalSince(lastFetch) < Self.refreshInterval { return }
        lastFetch = now
        // Its own Task, so leaving the home screen mid-fetch doesn't cancel it and lose the alerts.
        await Task {
            alerts = (try? await ServiceAlert.fetchFromNetwork(session: session)) ?? []
        }.value
    }
}
