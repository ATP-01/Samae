// SPDX-License-Identifier: GPL-3.0-only
//
//  TendiesCatalog.swift
//  Online .tendies wallpaper catalogue + local import storage.
//
//  Catalogue data comes from the community Nugget-Wallpapers repo. Downloads
//  and imports live in the app sandbox (Documents/Facet/PosterImports), so no
//  Hotd0g access is needed until the user taps Apply (see PosterStore).
//

import Foundation

// MARK: - Model

struct Tendies: Identifiable, Codable, Hashable {
    let id: Int
    let name: String
    let description: String?
    let url: String
    let preview: String
    let authors: String?
    let contest: String?

    /// Directory the JSON was fetched from; relative preview/url paths resolve
    /// against it, so a custom repo works as well as the default one.
    var base: String = "https://raw.githubusercontent.com/SerStars/Nugget-Wallpapers/main/"

    enum CodingKeys: String, CodingKey { case id, name, description, url, preview, authors, contest }

    private func resolve(_ path: String) -> URL? {
        if let direct = URL(string: path), direct.scheme != nil { return direct }
        return URL(string: base + path)
    }
    var previewURL: URL? { resolve(preview) }
    var downloadURL: URL? { resolve(url) }
}

// MARK: - Catalogue service

struct TendiesService {
    static let defaultURLs = [
        "https://raw.githubusercontent.com/SerStars/Nugget-Wallpapers/main/wallpapers-custom.json",
        "https://raw.githubusercontent.com/SerStars/Nugget-Wallpapers/main/wallpapers-apple.json",
    ]

    let urls: [URL]

    /// Empty string → the built-in SerStars repo (both JSON feeds). A non-empty
    /// string → that single custom JSON feed only.
    init(urlString: String = "") {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty, let custom = URL(string: trimmed) {
            urls = [custom]
        } else {
            urls = TendiesService.defaultURLs.compactMap { URL(string: $0) }
        }
    }

    private func fetch(from url: URL) async throws -> [Tendies] {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
            throw URLError(.badServerResponse)
        }
        let base = url.deletingLastPathComponent().absoluteString
        let items = try JSONDecoder().decode([Tendies].self, from: data)
        return items.map { var t = $0; t.base = base; return t }
    }

    func fetchAll() async throws -> [Tendies] {
        if urls.count == 1 { return try await fetch(from: urls[0]).uniqued() }
        var all: [Tendies] = []
        for url in urls { all += (try? await fetch(from: url)) ?? [] }
        guard !all.isEmpty else { throw URLError(.badServerResponse) }
        return all.uniqued()
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

// MARK: - Local imports

/// The folder `.tendies` packs are staged in before they are applied.
enum PosterPaths {
    static var importsDir: URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Facet/PosterImports", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}

@MainActor
func downloadTendies(_ wallpaper: Tendies) async throws -> URL {
    guard let url = wallpaper.downloadURL else { throw URLError(.badURL) }
    let (data, response) = try await URLSession.shared.data(from: url)
    guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
        throw URLError(.badServerResponse)
    }
    let dest = PosterPaths.importsDir.appendingPathComponent(url.lastPathComponent)
    try data.write(to: dest, options: .atomic)
    return dest
}

/// Observable list of staged `.tendies` files the user has imported.
@MainActor
final class PosterImports: ObservableObject {
    @Published private(set) var files: [URL] = []

    init() { reload() }

    func reload() {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: PosterPaths.importsDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        files = urls.sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Copies a user-picked file into the imports folder (security-scoped safe).
    func append(_ url: URL) {
        let needsStop = url.startAccessingSecurityScopedResource()
        defer { if needsStop { url.stopAccessingSecurityScopedResource() } }
        let dest = PosterPaths.importsDir.appendingPathComponent(url.lastPathComponent)
        if url.standardizedFileURL != dest.standardizedFileURL {
            try? FileManager.default.removeItem(at: dest)
            try? FileManager.default.copyItem(at: url, to: dest)
        }
        reload()
    }

    func remove(at offsets: IndexSet) {
        for index in offsets where files.indices.contains(index) {
            try? FileManager.default.removeItem(at: files[index])
        }
        reload()
    }

    func clear() {
        for file in files { try? FileManager.default.removeItem(at: file) }
        reload()
    }
}

// MARK: - Catalogue view-model

@MainActor
final class TendiesVM: ObservableObject {
    private static let repoKey = "wallpaperRepoURL"
    @Published var wallpapers: [Tendies] = []
    @Published var query = ""
    @Published var loading = false
    @Published var errorMessage: String?
    @Published var repoURL: String = UserDefaults.standard.string(forKey: TendiesVM.repoKey) ?? ""

    var filtered: [Tendies] {
        guard !query.isEmpty else { return wallpapers }
        return wallpapers.filter {
            $0.name.localizedCaseInsensitiveContains(query) ||
            ($0.description ?? "").localizedCaseInsensitiveContains(query) ||
            ($0.authors ?? "").localizedCaseInsensitiveContains(query)
        }
    }

    func load() async {
        guard !loading else { return }
        loading = true
        errorMessage = nil
        let trimmed = repoURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { UserDefaults.standard.removeObject(forKey: TendiesVM.repoKey) }
        else { UserDefaults.standard.set(trimmed, forKey: TendiesVM.repoKey) }
        do { wallpapers = try await TendiesService(urlString: trimmed).fetchAll() }
        catch { errorMessage = error.localizedDescription }
        loading = false
    }

    func useDefaultRepo() {
        repoURL = ""
        UserDefaults.standard.removeObject(forKey: TendiesVM.repoKey)
    }
}
