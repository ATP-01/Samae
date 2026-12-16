// SPDX-License-Identifier: GPL-3.0-only
//
//  PosterStore.swift
//  PosterBoard (.tendies) wallpaper engine.
//
//  Ported from ruter's "mond" PosterBoard helper, but every write to a
//  protected location goes through Samae's Hotd0g access transport instead of
//  a raw FileManager write, so it works through the same carrier/blobswap
//  grant the rest of the app uses. Unzipping relies on ZIPFoundation.
//

import Foundation
import ZIPFoundation
import CryptoKit

// MARK: - Errors

enum PosterError: LocalizedError {
    case containerNotFound
    case notArchive(URL)
    case invalidArchive(URL, String)
    case noDescriptors(URL)

    var errorDescription: String? {
        switch self {
        case .containerNotFound:
            return L("Could not find the PosterBoard container. Set up access first.")
        case .notArchive(let url):
            return String(format: L("%@ is not a valid .tendies archive."), url.lastPathComponent)
        case .invalidArchive(let url, let reason):
            return String(format: L("%@ is an invalid .tendies archive: %@"), url.lastPathComponent, reason)
        case .noDescriptors(let url):
            return String(format: L("No wallpaper descriptors were found in %@."), url.lastPathComponent)
        }
    }
}

// MARK: - Engine

/// Applies `.tendies` wallpaper packs to the on-device PosterBoard descriptor
/// store. One shared instance; all protected I/O is funneled through Hotd0g.
enum PosterStore {
    struct Report { let written: Int }

    private static let fm = FileManager.default

    // PosterBoard provider extensions.
    static let collectionsExt = "com.apple.WallpaperKit.CollectionsPoster"
    static let photosExt = "com.apple.PhotosUIPrivate.PhotosPosterProvider"
    static let mercuryExt = "com.apple.MercuryPoster"
    static let extVersion = "61"

    private static let containerRoots = [
        "/private/var/mobile/Containers/Data/Application",
        "/private/var/mobile/Containers/Data/InternalDaemon",
        "/private/var/mobile/Containers/Data/PluginKitPlugin",
    ]

    private static func extensionsRoot(container: URL) -> URL {
        container
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("PRBPosterExtensionDataStore")
            .appendingPathComponent(extVersion)
            .appendingPathComponent("Extensions")
    }

    private static func descriptorsURL(container: URL, ext: String) -> URL {
        extensionsRoot(container: container)
            .appendingPathComponent(ext)
            .appendingPathComponent("descriptors")
    }

    /// Locates the PosterBoard data container. Each root is granted through
    /// Hotd0g first so the subsequent directory reads see it.
    static func findContainer(log: (String) -> Void = { _ in }) throws -> URL {
        for root in containerRoots {
            try? Hotd0g.grant(root)
            let rootURL = URL(fileURLWithPath: root, isDirectory: true)
            guard let children = try? fm.contentsOfDirectory(
                at: rootURL, includingPropertiesForKeys: [.isDirectoryKey], options: []
            ) else { continue }

            for child in children {
                guard (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
                else { continue }
                let extensions = extensionsRoot(container: child)
                try? Hotd0g.grant(child.path)
                var isDir = ObjCBool(false)
                if fm.fileExists(atPath: extensions.path, isDirectory: &isDir), isDir.boolValue {
                    log("found PosterBoard container: \(child.lastPathComponent)")
                    return child
                }
            }
        }
        throw PosterError.containerNotFound
    }

    /// Applies each `.tendies` pack, returning how many descriptors were written.
    @discardableResult
    static func apply(at urls: [URL], log: (String) -> Void = { _ in }) throws -> Report {
        let container = try findContainer(log: log)
        var written = 0

        for url in urls {
            let unzipDir = try unzip(url, log: log)
            defer { try? fm.removeItem(at: unzipDir) }

            let descriptors = try findDescriptors(in: unzipDir)
            guard !descriptors.isEmpty else { throw PosterError.noDescriptors(url) }

            for (ext, folders) in descriptors {
                for folder in folders where !isJunk(folder) && isDirectory(folder) {
                    // Stable, content-derived folder name so applying the SAME
                    // pack again overwrites its descriptor instead of adding a
                    // duplicate wallpaper. Computed before the id is randomized.
                    let name = ext == mercuryExt ? folder.lastPathComponent : stableName(for: folder)
                    if ext != mercuryExt { randomizeID(in: folder) }
                    try writeDescriptor(at: folder, container: container, ext: ext, name: name)
                    written += 1
                    log("wrote descriptor from \(folder.lastPathComponent) → \(ext) [\(name)]")
                }
            }
        }
        return Report(written: written)
    }

    /// Clears every installed descriptor. Each removal is granted by Hotd0g.
    static func reset(log: (String) -> Void = { _ in }) throws {
        let container = try findContainer(log: log)
        let root = extensionsRoot(container: container)
        try? Hotd0g.grant(root.path)
        guard fm.fileExists(atPath: root.path) else { return }

        for ext in (try? fm.contentsOfDirectory(atPath: root.path)) ?? [] {
            let desc = root.appendingPathComponent(ext).appendingPathComponent("descriptors")
            try? Hotd0g.grant(desc.path)
            guard fm.fileExists(atPath: desc.path) else { continue }
            for item in (try? fm.contentsOfDirectory(atPath: desc.path)) ?? [] {
                try? Hotd0g.remove(desc.appendingPathComponent(item).path)
                log("removed descriptor \(item)")
            }
        }
    }

    // MARK: - Archive handling (app-sandbox temp dir — no Hotd0g needed)

    private static func unzip(_ url: URL, log: (String) -> Void) throws -> URL {
        guard let data = try? Data(contentsOf: url), data.count >= 4,
              data[0] == 0x50, data[1] == 0x4B else {
            throw PosterError.notArchive(url)
        }
        let dest = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        do { try fm.unzipItem(at: url, to: dest) }
        catch { throw PosterError.invalidArchive(url, String(describing: error)) }
        let removed = purgeJunk(in: dest)
        log("unpacked \(url.lastPathComponent) (\(data.count) bytes)"
            + (removed > 0 ? ", removed \(removed) junk file(s)" : ""))
        return dest
    }

    /// Files that archivers on macOS/Windows add and that are never part of a
    /// wallpaper: Finder metadata, AppleDouble resource forks, thumbnails.
    static func isJunk(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        switch name.lowercased() {
        case ".ds_store", "__macosx", ".localized", "thumbs.db", "desktop.ini",
             ".spotlight-v100", ".trashes", ".fseventsd", ".apdisk":
            return true
        default:
            return name.hasPrefix("._")
        }
    }

    private static func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    }

    /// Deletes junk from the unpacked archive (app sandbox temp dir, so a plain
    /// FileManager removal is fine). Returns how many items were removed.
    @discardableResult
    private static func purgeJunk(in root: URL) -> Int {
        var junk: [URL] = []
        if let walker = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: []) {
            for case let item as URL in walker where isJunk(item) {
                junk.append(item)
                if isDirectory(item) { walker.skipDescendants() }
            }
        }
        var removed = 0
        for item in junk where (try? fm.removeItem(at: item)) != nil { removed += 1 }
        return removed
    }

    /// Some packs wrap everything in one extra folder (e.g. "iPhone 18 Pro/Container/…").
    /// Step into such single-folder wrappers until something recognizable appears.
    private static func unwrap(_ root: URL) -> URL {
        var current = root
        for _ in 0..<4 {
            let items = ((try? fm.contentsOfDirectory(at: current, includingPropertiesForKeys: [.isDirectoryKey], options: [])) ?? [])
                .filter { !isJunk($0) }
            guard items.count == 1, let only = items.first, isDirectory(only) else { break }
            let name = only.lastPathComponent.lowercased()
            if name == "container" || isDescriptorContainer(only) { break }
            current = only
        }
        return current
    }

    private static func findDescriptors(in unpacked: URL) throws -> [String: [URL]] {
        var result: [String: [URL]] = [:]
        let root = unwrap(unpacked)
        let top = try fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [])
            .filter { !isJunk($0) }

        // Packs that ship a full "container" tree.
        if let container = top.first(where: { $0.lastPathComponent.lowercased() == "container" }) {
            let extDir = extensionsRoot(container: container)
            if fm.fileExists(atPath: extDir.path) {
                for ext in (try? fm.contentsOfDirectory(at: extDir, includingPropertiesForKeys: [.isDirectoryKey], options: [])) ?? []
                where !isJunk(ext) && isDirectory(ext) {
                    let d = ext.appendingPathComponent("descriptors")
                    if fm.fileExists(atPath: d.path) {
                        result[ext.lastPathComponent, default: []].append(contentsOf: descriptorFolders(in: d))
                    }
                }
                return result
            }
        }

        // Packs that ship bare descriptor folders by well-known name.
        for dir in top {
            switch dir.lastPathComponent.lowercased() {
            case "video-descriptor", "video-descriptors":
                result[photosExt, default: []].append(contentsOf: descriptorFolders(in: dir))
            case "mercury", "mercury-descriptor", "mercury-descriptors":
                result[mercuryExt, default: []].append(contentsOf: descriptorFolders(in: dir))
            case "descriptor", "descriptors", "ordered-descriptor", "ordered-descriptors":
                result[collectionsExt, default: []].append(contentsOf: descriptorFolders(in: dir))
            default:
                continue
            }
        }
        if !result.isEmpty { return result }

        // Fallback: walk the tree looking for descriptor markers.
        if let enumerator = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                          options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            for case let dir as URL in enumerator {
                guard !isJunk(dir),
                      (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
                if isDescriptorContainer(dir) {
                    result[posterExtension(for: dir), default: []].append(contentsOf: descriptorFolders(in: dir))
                    enumerator.skipDescendants()
                } else if isDescriptor(dir) {
                    result[posterExtension(for: dir), default: []].append(dir)
                }
            }
        }
        return result
    }

    private static func descriptorFolders(in dir: URL) -> [URL] {
        ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isDirectoryKey], options: [])) ?? [])
            .filter { !isJunk($0) && isDirectory($0) }
    }

    private static func isDescriptorContainer(_ dir: URL) -> Bool {
        switch dir.lastPathComponent.lowercased() {
        case "descriptor", "descriptors", "ordered-descriptor", "ordered-descriptors",
             "video-descriptor", "video-descriptors",
             "mercury", "mercury-descriptor", "mercury-descriptors":
            return true
        default:
            return false
        }
    }

    private static func isDescriptor(_ dir: URL) -> Bool {
        ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [])) ?? [])
            .contains { $0.lastPathComponent == "com.apple.posterkit.provider.descriptor.identifier" }
    }

    private static func posterExtension(for dir: URL) -> String {
        // ".../Extensions/<provider id>/descriptors" — trust the real provider id.
        let parent = dir.deletingLastPathComponent().lastPathComponent
        if dir.lastPathComponent.lowercased() == "descriptors", parent.hasPrefix("com.apple.") {
            return parent
        }
        let name = dir.lastPathComponent.lowercased()
        if name.hasPrefix("video") { return photosExt }
        if name.hasPrefix("mercury") { return mercuryExt }
        return collectionsExt
    }

    // MARK: - Writing (protected location — all through Hotd0g)

    /// Copies one descriptor folder into the container, writing every file via
    /// Hotd0g.writeCreating so the protected store accepts it.
    private static func writeDescriptor(at src: URL, container: URL, ext: String, name: String) throws {
        let destDir = descriptorsURL(container: container, ext: ext)
        let dest = destDir.appendingPathComponent(name)

        // Replace any existing descriptor of the same name (the dedupe step).
        try? Hotd0g.grant(dest.path)
        if fm.fileExists(atPath: dest.path) { try removeTree(at: dest) }
        try copyTree(from: src, to: dest)
    }

    /// A stable id for a descriptor folder, hashed from its file tree so the
    /// same wallpaper pack always maps to the same installed folder name.
    private static func stableName(for folder: URL) -> String {
        var hasher = SHA256()
        let base = folder.path
        var files: [(rel: String, url: URL)] = []
        if let en = fm.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey],
                                  options: [.skipsHiddenFiles, .skipsPackageDescendants]) {
            for case let f as URL in en where (try? f.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                let rel = f.path.hasPrefix(base) ? String(f.path.dropFirst(base.count)) : f.lastPathComponent
                files.append((rel, f))
            }
        }
        for entry in files.sorted(by: { $0.rel < $1.rel }) {
            hasher.update(data: Data(entry.rel.utf8))
            if let data = try? Data(contentsOf: entry.url) { hasher.update(data: data) }
        }
        let hex = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return "samae-" + String(hex.prefix(24))
    }

    /// Recursively writes a directory tree into a protected location.
    private static func copyTree(from src: URL, to dest: URL) throws {
        try ensureDirectory(dest)
        let items = try fm.contentsOfDirectory(at: src, includingPropertiesForKeys: [.isDirectoryKey], options: [])
        for item in items where !isJunk(item) {
            let target = dest.appendingPathComponent(item.lastPathComponent)
            if isDirectory(item) {
                try copyTree(from: item, to: target)
            } else {
                let data = try Data(contentsOf: item)
                try Hotd0g.writeCreating(target.path, data)
            }
        }
    }

    private static func removeTree(at url: URL) throws {
        if let children = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey], options: []) {
            for child in children {
                if (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                    try removeTree(at: child)
                } else {
                    try? Hotd0g.remove(child.path)
                }
            }
        }
        try? Hotd0g.remove(url.path)
    }

    /// Creates a directory inside a protected location by granting its parent.
    private static func ensureDirectory(_ url: URL) throws {
        if fm.fileExists(atPath: url.path) { return }
        try? Hotd0g.grant(url.deletingLastPathComponent().path)
        try? Hotd0g.grant(url.path)
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
    }

    /// Re-randomizes the descriptor identifier so re-imports don't collide.
    private static func randomizeID(in url: URL) {
        let id = Int.random(in: 9999...99999)
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return }
        for case let file as URL in enumerator {
            switch file.lastPathComponent {
            case "com.apple.posterkit.provider.descriptor.identifier":
                try? String(id).data(using: .utf8)?.write(to: file)
            case "com.apple.posterkit.provider.contents.userInfo":
                setPlistValue(key: "wallpaperRepresentingIdentifier", value: id, at: file)
            case "Wallpaper.plist":
                setPlistValue(key: "identifier", value: id, at: file)
            default:
                break
            }
        }
    }

    private static func setPlistValue(key: String, value: Any, at file: URL) {
        guard let data = fm.contents(atPath: file.path),
              var plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        else { return }
        plist[key] = value
        guard let updated = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        else { return }
        try? updated.write(to: file)
    }
}
