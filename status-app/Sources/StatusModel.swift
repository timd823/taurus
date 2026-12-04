import Foundation

struct StatusMilestone: Codable {
    let title: String
    let done: Bool
    let note: String?
    // "done", "todo" or "ios-only". Absent in older status files, where `done` alone decides.
    let state: String?
    // The part of the app the feature belongs to, shown above its title.
    let area: String?

    enum Kind {
        case done
        case todo
        case unavailable
    }

    var kind: Kind {
        if state == "ios-only" { return .unavailable }
        if state == "todo" { return .todo }
        if state == "done" { return .done }
        return done ? .done : .todo
    }
}

struct StatusLogEntry: Codable {
    let date: String
    let text: String
}

struct AppStatus: Codable {
    let overallPercent: Int
    let updated: String
    let summary: String
    let milestones: [StatusMilestone]
    let log: [StatusLogEntry]?
}

enum StatusFetchResult {
    case bundled
    case live(fetchedAt: Date)
    case failed(Error)
}

enum StatusStore {
    // Always points at this branch's copy, so a refresh picks up progress pushed after the
    // app was last installed, without needing a reinstall.
    private static let baseRemoteURL = URL(
        string: "https://raw.githubusercontent.com/timd823/taurus/Taurus-AndroidApp/status-app/Resources/status.json"
    )!

    static func loadBundled() -> AppStatus? {
        guard let url = Bundle.main.url(forResource: "status", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(AppStatus.self, from: data)
    }

    // Cache-busted and told to ignore every cache layer (device URLCache, GitHub's raw-content
    // CDN) so a refresh always reflects the latest push, not a stale copy from either side.
    static func fetchRemote(completion: @escaping (AppStatus?, StatusFetchResult) -> Void) {
        var components = URLComponents(url: baseRemoteURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "cachebust", value: String(Date().timeIntervalSince1970))]
        var request = URLRequest(url: components.url!)
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let task = URLSession.shared.dataTask(with: request) { data, _, error in
            guard let data, let status = try? JSONDecoder().decode(AppStatus.self, from: data) else {
                DispatchQueue.main.async { completion(nil, .failed(error ?? URLError(.badServerResponse))) }
                return
            }
            DispatchQueue.main.async { completion(status, .live(fetchedAt: Date())) }
        }
        task.resume()
    }
}
