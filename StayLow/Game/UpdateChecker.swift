import Foundation

/// Settings → Check for update: asks the App Store for the newest version of Stay Low.
/// Only checks when the player taps; nothing runs at launch or during play.
/// The request carries only the bundle ID and country, nothing about the player.
@MainActor
final class UpdateChecker: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String, url: URL)
        case failed
    }

    /// Stay Low 2D on the App Store.
    static let appStoreID = "6841689693"
    /// Used when the lookup fails or gives no link.
    static let appStoreURL = URL(string: "itms-apps://apps.apple.com/app/id\(appStoreID)")!
    /// The same page with the App Store's Write a Review open.
    static let writeReviewURL = URL(string: "itms-apps://apps.apple.com/app/id\(appStoreID)?action=write-review")!

    @Published private(set) var status: Status = .idle

    private let bundleID: String
    private let currentVersion: String
    private let session: URLSession

    init(
        bundleID: String = Bundle.main.bundleIdentifier ?? "com.mujassir.staylow",
        currentVersion: String = WhatsNew.appVersion,
        session: URLSession = .shared
    ) {
        self.bundleID = bundleID
        self.currentVersion = currentVersion
        self.session = session
    }

    func check() async {
        guard status != .checking else { return }
        status = .checking
        // The region's store first, so the player sees what their App Store shows;
        // without a country if the app isn't listed there.
        var latest: Lookup.Result?
        do {
            if let country = Locale.current.region?.identifier {
                latest = try await lookup(country: country)
            }
            if latest == nil {
                latest = try await lookup(country: nil)
            }
        } catch {
            status = .failed
            return
        }
        guard let latest else {
            status = .failed
            return
        }
        status = Self.status(current: currentVersion, latest: latest.version, url: latest.trackViewUrl)
    }

    /// Newer on the store: update; same or older (store not caught up yet): up to date.
    static func status(current: String, latest: String, url: URL?) -> Status {
        guard WhatsNew.compare(latest, current) == .orderedDescending else { return .upToDate }
        return .available(version: latest, url: url ?? appStoreURL)
    }

    // MARK: - Lookup

    private struct Lookup: Decodable {
        struct Result: Decodable {
            let version: String
            let trackViewUrl: URL?
        }
        let results: [Result]
    }

    private func lookup(country: String?) async throws -> Lookup.Result? {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")!
        var items = [URLQueryItem(name: "bundleId", value: bundleID)]
        if let country {
            items.append(URLQueryItem(name: "country", value: country.lowercased()))
        }
        components.queryItems = items
        var request = URLRequest(url: components.url!, cachePolicy: .reloadIgnoringLocalCacheData)
        request.timeoutInterval = 10
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(Lookup.self, from: data).results.first
    }
}
