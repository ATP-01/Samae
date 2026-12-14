// SPDX-License-Identifier: GPL-3.0-only
//
//  IconThemeRepoBrowser.swift
//  Online icon-theme repos (Cowabunga format) + custom JSON URL + importing a
//  Felicity/Cowabunga theme folder whose files are named by bundle identifier.
//

import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers
import ZIPFoundation

// MARK: - Model

struct IconTheme: Codable, Identifiable, Hashable {
    let name: String
    let description: String?
    let url: String
    let preview: String?
    let version: String?
    struct Contact: Codable, Hashable { let Twitter: String? }
    let contact: Contact?

    var id: String { name }
    var author: String? { contact?.Twitter }
}

// MARK: - Repo service + theme reading

enum IconThemeRepo {
    static let defaultRepoURL =
        "https://raw.githubusercontent.com/sourcelocation/Cowabunga-theme-repo/refs/heads/main/icon-themes.json"
    private static let customKey = "iconThemeRepoURL"

    static var savedCustomURL: String {
        get { UserDefaults.standard.string(forKey: customKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: customKey) }
    }

    /// Fetches the theme list and returns the base URL the relative paths resolve against.
    static func fetch(from urlString: String) async throws -> (themes: [IconTheme], base: URL) {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            throw IconThemeError.invalidInput(L("Invalid repository URL."))
        }
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
            throw IconThemeError.io(L("Could not load the repository."))
        }
        let themes = try JSONDecoder().decode([IconTheme].self, from: data)
        return (themes, url.deletingLastPathComponent())
    }

    static func absoluteURL(_ relative: String, base: URL) -> URL? {
        if let direct = URL(string: relative), direct.scheme != nil { return direct }
        return URL(string: relative, relativeTo: base)?.absoluteURL
    }

    // MARK: Downloading + extracting

    static func downloadZip(from url: URL) async throws -> URL {
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
            throw IconThemeError.io(L("Could not download the theme."))
        }
        let dest = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString + ".zip")
        try data.write(to: dest, options: .atomic)
        return dest
    }

    /// Unzips a theme archive and returns the icons it contains, named by bundle ID.
    static func icons(fromZipAt zipURL: URL) throws -> [IconImport] {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: out); try? FileManager.default.removeItem(at: zipURL) }
        do { try FileManager.default.unzipItem(at: zipURL, to: out) }
        catch { throw IconThemeError.io(L("The theme archive could not be opened.")) }
        return try icons(fromFolder: out, scoped: false)
    }

    /// Reads every `<bundleID>.png` / `<bundleID>-large.png` under a folder tree.
    static func icons(fromFolder folder: URL, scoped: Bool = true) throws -> [IconImport] {
        let stop = scoped ? folder.startAccessingSecurityScopedResource() : false
        defer { if stop { folder.stopAccessingSecurityScopedResource() } }

        guard let walker = FileManager.default.enumerator(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]) else {
            throw IconThemeError.io(L("The folder could not be read."))
        }
        var seen = Set<String>()
        var result: [IconImport] = []
        for case let file as URL in walker {
            guard file.pathExtension.lowercased() == "png",
                  let bundleID = bundleID(fromFileName: file.lastPathComponent),
                  seen.insert(bundleID.lowercased()).inserted,
                  let png = render(file) else { continue }
            result.append(IconImport(id: bundleID, title: IconThemeStore.friendlyName(for: bundleID), png: png))
        }
        guard !result.isEmpty else {
            throw IconThemeError.invalidInput(L("No icons named by Bundle ID were found."))
        }
        return result.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    /// Parses a bundle ID from a theme filename: strips `.png`, a `-large`/`@2x`
    /// suffix and any surrounding whitespace, then validates it. Theme assets
    /// such as `ClockIconBackgroundSquare.png` fail validation and are skipped.
    static func bundleID(fromFileName name: String) -> String? {
        var base = (name as NSString).deletingPathExtension.trimmingCharacters(in: .whitespaces)
        for suffix in ["-large", "@3x", "@2x"] where base.hasSuffix(suffix) {
            base = String(base.dropLast(suffix.count)); break
        }
        base = base.trimmingCharacters(in: .whitespaces)
        return IconLayout.validBundleID(base) ? base : nil
    }

    /// Downsamples a PNG on disk to a 256×256 icon, matching the manual importer.
    static func render(_ fileURL: URL) -> Data? {
        autoreleasepool {
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 512,
            ]
            guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil),
                  let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
                return nil
            }
            return Skins.png(from: UIImage(cgImage: cg), size: CGSize(width: 256, height: 256))
        }
    }
}

// MARK: - Online browser

struct IconThemeRepoBrowser: View {
    /// Called with the icons read from the chosen theme; the batch screen reviews them.
    let onImport: ([IconImport]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var repoURL = IconThemeRepo.savedCustomURL.isEmpty
        ? IconThemeRepo.defaultRepoURL : IconThemeRepo.savedCustomURL
    @State private var themes: [IconTheme] = []
    @State private var base: URL?
    @State private var loading = false
    @State private var working: String?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField(L("Repository JSON URL"), text: $repoURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.caption.monospaced())
                    HStack {
                        Button(L("Load")) { Task { await load() } }
                            .disabled(loading || repoURL.trimmingCharacters(in: .whitespaces).isEmpty)
                        Spacer()
                        Button(L("Use default repo")) {
                            repoURL = IconThemeRepo.defaultRepoURL
                            IconThemeRepo.savedCustomURL = ""
                            Task { await load() }
                        }
                        .foregroundStyle(.secondary)
                    }
                } footer: {
                    Text(L("Paste any Cowabunga-format icon-themes.json URL, or use the built-in repo."))
                }

                if let error {
                    Text(error).foregroundStyle(.red)
                }

                if loading {
                    HStack { ProgressView(); Text(L("Loading themes…")) }
                } else {
                    ForEach(themes) { theme in
                        Button { Task { await pick(theme) } } label: { row(theme) }
                            .disabled(working != nil)
                    }
                }
            }
            .navigationTitle(Text(verbatim: "Theme Repo"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Cancel")) { dismiss() }
                }
            }
            .overlay {
                if let working {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text(working).font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .task { if themes.isEmpty { await load() } }
        }
    }

    private func row(_ theme: IconTheme) -> some View {
        HStack(spacing: 12) {
            if let p = theme.preview, let b = base, let url = IconThemeRepo.absoluteURL(p, base: b) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else { Color(.secondarySystemFill) }
                }
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(theme.name).font(.body.weight(.medium))
                if let d = theme.description, !d.isEmpty {
                    Text(d).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                if let a = theme.author, !a.isEmpty {
                    Text(a).font(.caption2).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "square.and.arrow.down").foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private func load() async {
        loading = true; error = nil
        defer { loading = false }
        do {
            let trimmed = repoURL.trimmingCharacters(in: .whitespaces)
            let (list, baseURL) = try await IconThemeRepo.fetch(from: trimmed)
            themes = list; base = baseURL
            IconThemeRepo.savedCustomURL = (trimmed == IconThemeRepo.defaultRepoURL) ? "" : trimmed
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func pick(_ theme: IconTheme) async {
        guard let b = base, let url = IconThemeRepo.absoluteURL(theme.url, base: b) else {
            error = L("This theme has no valid download URL."); return
        }
        working = L("Downloading") + " \(theme.name)…"
        defer { working = nil }
        do {
            let zip = try await IconThemeRepo.downloadZip(from: url)
            let icons = try await Task.detached(priority: .userInitiated) {
                try IconThemeRepo.icons(fromZipAt: zip)
            }.value
            onImport(icons)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Theme folder picker (On My iPhone / Files)

struct ThemeFolderPicker: UIViewControllerRepresentable {
    let onPick: @MainActor (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: @MainActor (URL) -> Void
        private var done = false
        init(onPick: @escaping @MainActor (URL) -> Void) { self.onPick = onPick }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard !done, let url = urls.first else { return }
            done = true
            onPick(url)
        }
    }
}
