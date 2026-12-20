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
import Darwin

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

    /// One wallpaper descriptor this app installed, tracked in a JSON manifest
    /// in the app's own Documents so the user can delete them individually.
    struct InstalledWallpaper: Identifiable, Codable, Equatable {
        let id: String      // descriptor folder name (a UUID)
        let ext: String     // PosterBoard provider extension bundle id
        var name: String    // friendly label (from the .tendies file name)
        var date: Date
    }

    private static var manifestURL: URL {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("Samae", isDirectory: true)
                   .appendingPathComponent("poster-installed.json")
    }

    /// The wallpapers recorded as installed, newest first.
    static func installedWallpapers() -> [InstalledWallpaper] {
        guard let data = try? Data(contentsOf: manifestURL),
              let list = try? JSONDecoder().decode([InstalledWallpaper].self, from: data)
        else { return [] }
        return list.sorted { $0.date > $1.date }
    }

    private static func saveManifest(_ list: [InstalledWallpaper]) {
        let dir = manifestURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(list) { try? data.write(to: manifestURL) }
    }

    private static func recordInstalled(_ entries: [InstalledWallpaper]) {
        guard !entries.isEmpty else { return }
        var list = installedWallpapers()
        for e in entries {
            list.removeAll { $0.id == e.id }   // re-applied pack: keep one entry
            list.append(e)
        }
        saveManifest(list)
    }

    private static let fm = FileManager.default

    // PosterBoard provider extensions.
    static let collectionsExt = "com.apple.WallpaperKit.CollectionsPoster"
    // Modern (iOS 26+) Posters app collections provider. Collections descriptors
    // are installed here too so wallpapers also appear under the new Posters app.
    static let collectionsModernExt = "com.apple.Posters.CollectionsPosterApp"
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
        var records: [InstalledWallpaper] = []

        for url in urls {
            let packName = url.deletingPathExtension().lastPathComponent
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
                    // Collections wallpapers go to EXACTLY ONE provider: the
                    // active one, identified by a ProviderInfo.plist in its
                    // extension folder. Writing the same UUID to both the legacy
                    // and the modern Posters extension makes PosterBoard trap in
                    // +[PFPosterCollection postersByUUID:] and never open.
                    let target = ext == collectionsExt
                        ? collectionsTarget(container: container, log: log)
                        : ext
                    try writeDescriptor(at: folder, container: container, ext: target, name: name)
                    log("wrote descriptor from \(folder.lastPathComponent) → \(target) [\(name)]")
                    written += 1
                    let used = records.filter { $0.name.hasPrefix(packName) }.count
                    let label = used == 0 ? packName : "\(packName) (\(used + 1))"
                    records.append(InstalledWallpaper(id: name, ext: target, name: label, date: Date()))
                }
            }
        }
        recordInstalled(records)
        return Report(written: written)
    }

    /// Deletes one installed wallpaper: its descriptor folder and its manifest
    /// entry. Removing a folder PosterBoard no longer lists is harmless.
    static func remove(_ item: InstalledWallpaper, log: (String) -> Void = { _ in }) throws {
        let container = try findContainer(log: log)
        let dir = descriptorsURL(container: container, ext: item.ext).appendingPathComponent(item.id)
        try? Hotd0g.grant(dir.path)
        if fm.fileExists(atPath: dir.path) { try removeTree(at: dir) }
        var list = installedWallpapers()
        list.removeAll { $0.id == item.id }
        saveManifest(list)
        log("removed wallpaper \(item.name) [\(item.id)]")
    }

    /// Installs a descriptor folder that was built locally (e.g. a generated
    /// video wallpaper) into PosterBoard, reusing the same dedupe, id
    /// randomization, write path and manifest tracking as pack imports.
    /// Returns the installed descriptor id (UUID folder name).
    @discardableResult
    static func installLocalDescriptor(at folder: URL, ext: String, label: String,
                                       log: (String) -> Void = { _ in }) throws -> String {
        let container = try findContainer(log: log)
        // Collections wallpapers must target the single active provider (the one
        // with ProviderInfo.plist); writing both crashes PosterBoard.
        let target = ext == collectionsExt
            ? collectionsTarget(container: container, log: log)
            : ext
        let name = stableName(for: folder)
        randomizeID(in: folder)
        try writeDescriptor(at: folder, container: container, ext: target, name: name)
        recordInstalled([InstalledWallpaper(id: name, ext: target, name: label, date: Date())])
        log("installed local descriptor \(label) → \(target) [\(name)]")
        return name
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
                try? removeTree(at: desc.appendingPathComponent(item))
                log("removed descriptor \(item)")
            }
        }
        clearRenderStaging(container: container, log: log)
        saveManifest([])
    }

    /// Empties PosterBoard's render-staging folders. When a descriptor can't be
    /// rendered, PosterBoard retries and leaves thousands of stub dirs under
    /// com.apple.PosterKit/temp; that backlog keeps it looping and can stop it
    /// opening even after the bad descriptor is gone. Safe to wipe — it is
    /// transient staging that PosterBoard rebuilds on demand.
    private static func clearRenderStaging(container: URL, log: (String) -> Void = { _ in }) {
        let support = container
            .appendingPathComponent("Library")
            .appendingPathComponent("Application Support")
            .appendingPathComponent("com.apple.PosterKit")
        for sub in ["temp", "trash"] {
            let dir = support.appendingPathComponent(sub)
            try? Hotd0g.grant(dir.path)
            guard fm.fileExists(atPath: dir.path) else { continue }
            let items = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
            for item in items { try? removeTree(at: dir.appendingPathComponent(item)) }
            if !items.isEmpty { log("cleared \(items.count) item(s) from com.apple.PosterKit/\(sub)") }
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
    private static let providerInfoName = "ProviderInfo.plist"

    private static func hasProviderInfo(_ extDir: URL) -> Bool {
        fm.fileExists(atPath: extDir.appendingPathComponent(providerInfoName).path)
    }

    /// Collections wallpapers must target exactly ONE provider extension — the
    /// active one, whose extension folder carries ProviderInfo.plist. Writing
    /// the same descriptor UUID to both the legacy WallpaperKit provider and the
    /// modern Posters app provider makes PosterBoard trap in
    /// +[PFPosterCollection postersByUUID:] while it loads its data store, so the
    /// wallpaper picker never opens. Prefer the legacy provider when it has
    /// ProviderInfo.plist; otherwise use the modern provider, ensuring it has one.
    private static func collectionsTarget(container: URL, log: (String) -> Void) -> String {
        let root = extensionsRoot(container: container)
        let legacyDir = root.appendingPathComponent(collectionsExt)
        try? Hotd0g.grant(legacyDir.path)
        if hasProviderInfo(legacyDir) {
            log("collections provider: \(collectionsExt) (has ProviderInfo.plist)")
            return collectionsExt
        }
        let modernDir = root.appendingPathComponent(collectionsModernExt)
        try? Hotd0g.grant(modernDir.path)
        if !hasProviderInfo(modernDir) {
            ensureProviderInfo(at: modernDir, copyingFrom: legacyDir, log: log)
        }
        log("collections provider: \(collectionsModernExt)")
        return collectionsModernExt
    }

    /// Makes sure `extDir` has a ProviderInfo.plist: copies the legacy provider's
    /// when present, otherwise writes a minimal valid keyed archive PosterBoard
    /// repopulates on its next refresh.
    private static func ensureProviderInfo(at extDir: URL, copyingFrom legacyDir: URL, log: (String) -> Void) {
        let dest = extDir.appendingPathComponent(providerInfoName)
        let legacy = legacyDir.appendingPathComponent(providerInfoName)
        if let data = (try? Hotd0g.readOptional(legacy.path)) ?? nil, !data.isEmpty {
            try? Hotd0g.writeCreating(dest.path, data)
            log("copied ProviderInfo.plist into \(extDir.lastPathComponent)")
            return
        }
        if let data = try? NSKeyedArchiver.archivedData(withRootObject: [String: String](), requiringSecureCoding: false) {
            try? Hotd0g.writeCreating(dest.path, data)
            log("created ProviderInfo.plist in \(extDir.lastPathComponent)")
        }
    }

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
        // PosterBoard keys each descriptor by its folder name, which must be a
        // UUID string. Format the first 16 hash bytes as an uppercase UUID so
        // the name is both a valid UUID *and* stable per pack content (dedupe).
        let bytes = Array(hasher.finalize().prefix(16))
        let h = bytes.map { String(format: "%02X", $0) }.joined()
        func seg(_ a: Int, _ b: Int) -> Substring {
            h[h.index(h.startIndex, offsetBy: a)..<h.index(h.startIndex, offsetBy: b)]
        }
        return "\(seg(0, 8))-\(seg(8, 12))-\(seg(12, 16))-\(seg(16, 20))-\(seg(20, 32))"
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
        try? Hotd0g.grant(url.path)
        let path = url.path
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir) else { return }
        if isDir.boolValue {
            for child in (try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil, options: [])) ?? [] {
                try removeTree(at: child)
            }
            // A directory needs rmdir once empty; Hotd0g.remove/FileManager
            // can't drop it. Fall back to Hotd0g only if the syscall is denied.
            if rmdir(path) != 0 { try? Hotd0g.remove(path) }
        } else {
            if unlink(path) != 0 { try? Hotd0g.remove(path) }
        }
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
        // Descriptors that ship suggestion metadata have their identifiers
        // cross-referenced across three files: suggestionMetadata ⇄
        // descriptor.identifier ⇄ Wallpaper.plist. Rewriting one without the
        // others desynchronizes PosterKit's suggestion lookup — and on iOS 26
        // the modern Posters app (com.apple.Posters.CollectionsPosterApp)
        // resolves wallpapers through that lookup, so a desynced descriptor
        // makes it loop and PosterBoard never opens. Leave these untouched.
        let suggestionMeta = url.appendingPathComponent(
            "com.apple.posterkit.provider.identifierURL.suggestionMetadata.plist")
        if fm.fileExists(atPath: suggestionMeta.path) { return }

        let id = Int.random(in: 9999...99999)
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey],
                                             options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return }
        for case let file as URL in enumerator {
            let fileName = file.lastPathComponent
            if fileName == "com.apple.posterkit.provider.descriptor.identifier" {
                // Only numeric identifiers may be randomized. Mercury, Unity and
                // Kaleidoscope use symbolic string ids (e.g. "v6x.colorA") that
                // must stay intact or the extension can't resolve the descriptor.
                if let content = try? String(contentsOf: file, encoding: .utf8),
                   Int(content.trimmingCharacters(in: .whitespacesAndNewlines)) != nil {
                    try? String(id).data(using: .utf8)?.write(to: file)
                }
            } else if fileName == "com.apple.posterkit.provider.contents.userInfo" {
                // Only update when the key already exists, so we never graft an
                // identifier onto a descriptor that didn't reference one.
                setPlistValue(key: "wallpaperRepresentingIdentifier", value: id, at: file, onlyIfPresent: true)
            } else if fileName.hasSuffix("Wallpaper.plist") {
                // Match prefixed names too (e.g. "<id>.Wallpaper.plist"), not
                // just the bare "Wallpaper.plist", so the identifier stays in
                // sync with descriptor.identifier.
                setPlistValue(key: "identifier", value: id, at: file)
            }
        }
    }

    private static func setPlistValue(key: String, value: Any, at file: URL, onlyIfPresent: Bool = false) {
        guard let data = fm.contents(atPath: file.path),
              var plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        else { return }
        if onlyIfPresent && plist[key] == nil { return }
        plist[key] = value
        guard let updated = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        else { return }
        try? updated.write(to: file)
    }
}
