// SPDX-License-Identifier: GPL-3.0-only
//
//  UpdateChecker.swift
//  Checks the GitHub "latest release" and reports when it is newer than the
//  installed build. Network-only; nothing is downloaded or installed.
//

import Foundation

struct UpdateInfo: Equatable {
    let version: String      // cleaned tag, e.g. "1.6"
    let url: URL             // release page to open
    let notes: String?       // release body (may be long)
}

enum UpdateChecker {
    private static let checkedKey = "Samae.update.lastCheck"
    private static let interval: TimeInterval = 6 * 60 * 60   // at most every 6h

    /// Compares two dotted version strings numerically (missing parts = 0).
    /// "v1.6" > "1.5" → true, "1.5.1" > "1.5" → true.
    static func isNewer(_ remote: String, than local: String) -> Bool {
        func parts(_ s: String) -> [Int] {
            s.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
                .split(separator: ".")
                .map { Int($0.prefix { $0.isNumber }) ?? 0 }
        }
        let r = parts(remote), l = parts(local)
        for i in 0..<max(r.count, l.count) {
            let a = i < r.count ? r[i] : 0
            let b = i < l.count ? l[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    /// Fetches the latest release and returns update info only when it is newer
    /// than the current version. Returns nil on any error or when up to date.
    static func fetchLatest(currentVersion: String) async -> UpdateInfo? {
        var request = URLRequest(url: Brand.latestReleaseAPI, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Samae/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        // Ignore drafts / prereleases.
        if (json["draft"] as? Bool) == true || (json["prerelease"] as? Bool) == true { return nil }
        guard let tag = json["tag_name"] as? String, !tag.isEmpty,
              isNewer(tag, than: currentVersion) else { return nil }

        let cleaned = tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
        let urlString = (json["html_url"] as? String) ?? Brand.releases.absoluteString
        let url = URL(string: urlString) ?? Brand.releases
        let notes = (json["body"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return UpdateInfo(version: cleaned, url: url, notes: (notes?.isEmpty == true) ? nil : notes)
    }

    static var isCheckDue: Bool {
        let last = UserDefaults.standard.double(forKey: checkedKey)
        return Date().timeIntervalSince1970 - last >= interval
    }

    static func markChecked() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: checkedKey)
    }
}

/// Publishes an available update for the UI to show as an in-app banner.
@MainActor
final class UpdateModel: ObservableObject {
    @Published var available: UpdateInfo?

    /// Checks at most every few hours, and only surfaces a version the user has
    /// not already dismissed.
    func checkIfDue(force: Bool = false) async {
        guard force || UpdateChecker.isCheckDue else { return }
        let current = Brand.version
        let info = await UpdateChecker.fetchLatest(currentVersion: current)
        UpdateChecker.markChecked()
        guard let info else { available = nil; return }
        let dismissed = UserDefaults.standard.string(forKey: "Samae.update.dismissed") ?? ""
        available = (dismissed == info.version) ? nil : info
    }

    func dismiss() {
        if let v = available?.version {
            UserDefaults.standard.set(v, forKey: "Samae.update.dismissed")
        }
        available = nil
    }
}
