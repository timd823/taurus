import Foundation

struct StatusMilestone: Codable {
    let title: String
    let done: Bool
    let note: String?
}

struct AppStatus: Codable {
    let overallPercent: Int
    let updated: String
    let summary: String
    let milestones: [StatusMilestone]
}

enum StatusStore {
    // Always points at this branch's copy, so a pull-to-refresh picks up progress
    // pushed after the app was last installed, without needing a reinstall.
    static let remoteURL = URL(
        string: "https://raw.githubusercontent.com/timd823/taurus/Taurus-AndroidApp/status-app/Resources/status.json"
    )!

    static func loadBundled() -> AppStatus? {
        guard let url = Bundle.main.url(forResource: "status", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(AppStatus.self, from: data)
    }

    static func fetchRemote(completion: @escaping (AppStatus?) -> Void) {
        let task = URLSession.shared.dataTask(with: remoteURL) { data, _, _ in
            guard let data, let status = try? JSONDecoder().decode(AppStatus.self, from: data) else {
                DispatchQueue.main.async { completion(nil) }
                return
            }
            DispatchQueue.main.async { completion(status) }
        }
        task.resume()
    }
}
