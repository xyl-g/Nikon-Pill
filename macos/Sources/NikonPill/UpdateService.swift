import Foundation

struct AppUpdateInfo: Sendable {
    let versionTag: String
    let downloadURL: URL
}

enum UpdateService {
    static let repoSlug = "xyl-g/Nikon-Pill"

    static func checkLatest(currentVersion: String) async throws -> AppUpdateInfo? {
        guard let apiURL = URL(string: "https://api.github.com/repos/\(repoSlug)/releases/latest") else {
            return nil
        }
        var request = URLRequest(url: apiURL)
        request.timeoutInterval = 8
        request.setValue("NikonPill/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tagName = json["tag_name"] as? String else {
            return nil
        }

        let latest = tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName
        guard isNewer(latest, than: currentVersion) else {
            return nil
        }

        let fallback = json["html_url"] as? String ?? "https://github.com/\(repoSlug)/releases"
        var targetURL = URL(string: fallback)
        if let assets = json["assets"] as? [[String: Any]],
           let dmg = assets.first(where: { ($0["name"] as? String)?.hasSuffix(".dmg") == true }),
           let dl = dmg["browser_download_url"] as? String,
           let dlURL = URL(string: dl) {
            targetURL = dlURL
        }
        guard let finalURL = targetURL else { return nil }
        return AppUpdateInfo(versionTag: tagName, downloadURL: finalURL)
    }

    static func isNewer(_ latest: String, than current: String) -> Bool {
        let parse: (String) -> [Int] = { s in
            s.split(separator: "-").first.map(String.init)?
                .split(separator: ".")
                .compactMap { Int($0) } ?? []
        }
        let l = parse(latest)
        let c = parse(current)
        let count = max(l.count, c.count)
        for i in 0..<count {
            let lv = i < l.count ? l[i] : 0
            let cv = i < c.count ? c[i] : 0
            if lv != cv { return lv > cv }
        }
        return false
    }
}
