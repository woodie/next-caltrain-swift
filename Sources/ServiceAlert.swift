import Foundation

struct ServiceAlert: Equatable {
    let trainIds: [Int]
    let text: String
    let periods: [Range<Date>]

    // The feed behind the Real-Time Alerts tab on caltrain.com.
    static let remoteURL = URL(string: "https://www.caltrain.com/gtfs/api/v1/servicealerts/Caltrain")!

    /// Fetches the alerts that name a train; throws on network/decode failure.
    static func fetchFromNetwork(session: any ScheduleHTTPClient = URLSession.shared) async throws -> [ServiceAlert] {
        let (data, response) = try await session.data(from: remoteURL)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw ScheduleError.invalidResponse
        }
        guard httpResponse.statusCode == 200 else {
            throw ScheduleError.server(httpResponse.statusCode)
        }
        return try FeedEntry.decoder.decode([FeedEntry].self, from: data)
            .map { ServiceAlert($0.alert) }
            .filter { !$0.trainIds.isEmpty && !$0.text.isEmpty }
    }

    /// What to show for the selected trip: every active alert for its trains, or "" if there are none.
    static func text(_ alerts: [ServiceAlert], trip: Trip?, swapped: Bool, now: Date = Date()) -> String {
        // Train numbers repeat every day, and alerts are only about today's trains.
        guard let trip, !trip.isFuture, !swapped else { return "" }
        var texts: [String] = []
        for alert in alerts where alert.isActive(at: now) && !texts.contains(alert.text) {
            if trip.legs.contains(where: { alert.trainIds.contains($0.trainId) }) {
                texts.append(alert.text)
            }
        }
        return texts.joined(separator: " • ")
    }

    private func isActive(at now: Date) -> Bool {
        periods.isEmpty || periods.contains { $0.contains(now) }
    }
}

private extension ServiceAlert {
    init(_ alert: FeedEntry.Alert) {
        // "CT:805" is train 805.
        trainIds = (alert.informedEntity ?? []).compactMap { entity in
            entity.trip?.tripId.split(separator: ":").last.flatMap { Int($0) }
        }
        let header = alert.headerText?.english ?? ""
        text = header.isEmpty ? alert.descriptionText?.english ?? "" : header
        periods = (alert.activePeriod ?? []).map { period in
            let start = period.start.map { Date(timeIntervalSince1970: $0) } ?? .distantPast
            let end = period.end.map { Date(timeIntervalSince1970: $0) } ?? .distantFuture
            return start..<max(start, end)
        }
    }
}

// The feed's own JSON shape, with only the keys used here.
private struct FeedEntry: Decodable {
    let alert: Alert

    struct Alert: Decodable {
        let activePeriod: [Period]?
        let informedEntity: [Entity]?
        let headerText: Translated?
        let descriptionText: Translated?
    }

    struct Period: Decodable {
        let start: TimeInterval?
        let end: TimeInterval?
    }

    struct Entity: Decodable {
        let trip: FeedTrip?
    }

    struct FeedTrip: Decodable {
        let tripId: String
    }

    struct Translated: Decodable {
        let translation: [Translation]?

        var english: String {
            let text = translation?.first { $0.language == "en" }?.text ?? ""
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    struct Translation: Decodable {
        let text: String
        let language: String
    }

    // The feed capitalizes its keys: "ActivePeriod" is activePeriod.
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .custom { path in FeedKey(path.last!) }
        return decoder
    }()
}

private struct FeedKey: CodingKey {
    let stringValue: String
    let intValue: Int?

    init(_ key: any CodingKey) {
        stringValue = key.stringValue.prefix(1).lowercased() + key.stringValue.dropFirst()
        intValue = key.intValue
    }

    init?(stringValue: String) { self.stringValue = stringValue; intValue = nil }
    init?(intValue: Int) { stringValue = String(intValue); self.intValue = intValue }
}
