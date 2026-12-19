// SPDX-License-Identifier: GPL-3.0-only
//
//  DialerThemeStore.swift
//  Replaces the Phone dialer key artwork in the MobilePhone app's
//  TelephonyUI cache. All protected I/O goes through Hotd0g, and the original
//  key images are backed up before the first change.
//
//  Layout of the cache (one per key, several appearance variants):
//    <phone-container>/Library/Caches/TelephonyUI-10/
//        en-1---mask.png  en-1---white.png  en-1--hi-mask.png  en-1--hi-white.png
//        en-2-A B C--mask.png ...  (mask = light, white = dark, "hi" = bold)
//

import Foundation
import UIKit
import Darwin

enum DialerThemeError: LocalizedError {
    case containerNotFound
    case cacheEmpty
    case io(String)

    var errorDescription: String? {
        switch self {
        case .containerNotFound:
            return L("Could not find the Phone app's dialer cache. Open the Phone app once, then try again.")
        case .cacheEmpty:
            return L("No dialer key images were found to theme.")
        case .io(let s):
            return L("Read/write failed: ") + s
        }
    }
}

/// One dialpad key and the token that appears in its file names.
struct DialerKey: Identifiable, Hashable {
    let id: String        // "1", "2" … "0", "*", "#"
    let token: String     // "-1-", "-2-A B C" …  (matches the file-name middle)
    var display: String { id }
}

enum DialerThemeStore {
    static let keys: [DialerKey] = [
        .init(id: "1", token: "-1-"), .init(id: "2", token: "-2-A B C"), .init(id: "3", token: "-3-D E F"),
        .init(id: "4", token: "-4-G H I"), .init(id: "5", token: "-5-J K L"), .init(id: "6", token: "-6-M N O"),
        .init(id: "7", token: "-7-P Q R S"), .init(id: "8", token: "-8-T U V"), .init(id: "9", token: "-9-W X Y Z"),
        .init(id: "*", token: "-*-"), .init(id: "0", token: "-0-+"), .init(id: "#", token: "-#-"),
    ]

    private static let fm = FileManager.default
    private static let appContainers = "/private/var/mobile/Containers/Data/Application"

    private static var backupDir: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Samae/DialerBackups", isDirectory: true)
    }

    // MARK: - Locating the cache

    /// Finds the MobilePhone data container's TelephonyUI cache by scanning the
    /// app-container folder for the one that holds the dialer key images.
    static func locateCache(log: (String) -> Void = { _ in }) throws -> URL {
        try? Hotd0g.grant(appContainers)
        let root = URL(fileURLWithPath: appContainers, isDirectory: true)
        let children = (try? fm.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        for child in children {
            guard (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            try? Hotd0g.grant(child.path)
            for name in ["TelephonyUI-10", "TelephonyUI-9", "TelephonyUI-8"] {
                let cache = child.appendingPathComponent("Library/Caches").appendingPathComponent(name)
                var isDir = ObjCBool(false)
                if fm.fileExists(atPath: cache.path, isDirectory: &isDir), isDir.boolValue,
                   hasDialerImages(cache) {
                    log("found dialer cache: \(child.lastPathComponent)/\(name)")
                    return cache
                }
            }
        }
        // No populated cache found: make sure TelephonyUI-10 at least exists in
        // the Phone app's container, creating it when missing, so the folder is
        // ready for iOS to fill once the dialer is opened.
        if let phone = phoneContainer(in: children) {
            let cache = phone.appendingPathComponent("Library/Caches")
                             .appendingPathComponent("TelephonyUI-10")
            var isDir = ObjCBool(false)
            if !(fm.fileExists(atPath: cache.path, isDirectory: &isDir) && isDir.boolValue) {
                ensureDirectory(cache.path)
                log("created dialer cache: \(phone.lastPathComponent)/TelephonyUI-10")
            }
            return cache
        }
        throw DialerThemeError.containerNotFound
    }

    /// The MobilePhone data container: the one whose container metadata names
    /// com.apple.mobilephone, else any container that already holds a
    /// TelephonyUI-* cache folder.
    private static func phoneContainer(in children: [URL]) -> URL? {
        for child in children where metadataBundleID(child) == "com.apple.mobilephone" {
            return child
        }
        for child in children {
            let caches = child.appendingPathComponent("Library/Caches").path
            if let names = try? fm.contentsOfDirectory(atPath: caches),
               names.contains(where: { $0.hasPrefix("TelephonyUI-") }) {
                return child
            }
        }
        return nil
    }

    /// The app bundle id a container belongs to, from its metadata plist.
    private static func metadataBundleID(_ container: URL) -> String? {
        let meta = container.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
        try? Hotd0g.grant(container.path)
        let data = ((try? Hotd0g.readOptional(meta.path)) ?? nil) ?? (try? Data(contentsOf: meta))
        guard let data,
              let d = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        else { return nil }
        return d["MCMMetadataIdentifier"] as? String
    }

    /// Deletes the whole TelephonyUI-10 cache folder so iOS regenerates the
    /// stock dialer keys on the next render. Returns the removed path.
    @discardableResult
    static func resetCache(log: (String) -> Void = { _ in }) throws -> String {
        try? Hotd0g.grant(appContainers)
        let root = URL(fileURLWithPath: appContainers, isDirectory: true)
        let children = (try? fm.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
        guard let phone = phoneContainer(in: children) else { throw DialerThemeError.containerNotFound }
        let cache = phone.appendingPathComponent("Library/Caches").appendingPathComponent("TelephonyUI-10")
        guard fm.fileExists(atPath: cache.path) else { return cache.path }
        try? Hotd0g.grant(cache.path)
        removeTree(cache.path)
        log("removed \(phone.lastPathComponent)/TelephonyUI-10")
        return cache.path
    }

    /// Recursively removes a file or directory via direct unlink/rmdir (the
    /// consumed sandbox extension is process-wide).
    private static func removeTree(_ path: String) {
        var st = stat()
        guard lstat(path, &st) == 0 else { return }
        if (st.st_mode & S_IFMT) == S_IFDIR {
            try? Hotd0g.grant(path)
            for k in (try? fm.contentsOfDirectory(atPath: path)) ?? [] { removeTree(path + "/" + k) }
            if rmdir(path) != 0 { try? fm.removeItem(atPath: path) }
        } else {
            if unlink(path) != 0 { try? Hotd0g.remove(path) }
        }
    }

    /// Creates `path` and any missing ancestors via mkdir, granting each parent
    /// through hotd0g first (the sandbox extension is process-wide).
    private static func ensureDirectory(_ path: String) {
        var isDir = ObjCBool(false)
        if fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue { return }
        let parent = (path as NSString).deletingLastPathComponent
        if parent.count > 1, !fm.fileExists(atPath: parent) { ensureDirectory(parent) }
        try? Hotd0g.grant(parent)
        _ = mkdir(path, 0o755)
    }

    private static func pngNames(in cache: URL) -> [String] {
        ((try? fm.contentsOfDirectory(atPath: cache.path)) ?? [])
            .filter { $0.lowercased().hasSuffix(".png") }
    }

    private static func hasDialerImages(_ cache: URL) -> Bool {
        pngNames(in: cache).contains { $0.contains("-mask.png") || $0.contains("-white.png") }
    }

    /// Region/locale prefix used in file names (e.g. "en"), read from the cache.
    private static func regCode(in cache: URL) -> String {
        guard let first = pngNames(in: cache).sorted().first,
              let token = first.split(separator: "-").first else { return "other" }
        return String(token)
    }

    /// All appearance-variant files that belong to one key.
    private static func files(for key: DialerKey, regCode: String, in cache: URL) -> [URL] {
        let prefix = regCode + key.token
        return pngNames(in: cache)
            .filter { $0.hasPrefix(prefix) }
            .map { cache.appendingPathComponent($0) }
    }

    /// A representative file for a key's preview (prefer the light "mask" variant).
    private static func representative(for key: DialerKey, regCode: String, in cache: URL) -> URL? {
        let all = files(for: key, regCode: regCode, in: cache)
        return all.first { $0.lastPathComponent.contains("--mask.") }
            ?? all.first { $0.lastPathComponent.contains("--white.") }
            ?? all.first
    }

    // MARK: - Reading current keys

    struct Snapshot {
        let cache: URL
        let regCode: String
        /// Current preview PNG per key id (downsized for the grid).
        let previews: [String: Data]
    }

    static func load(log: (String) -> Void = { _ in }) throws -> Snapshot {
        let cache = try locateCache(log: log)
        let code = regCode(in: cache)
        var previews: [String: Data] = [:]
        for key in keys {
            guard let url = representative(for: key, regCode: code, in: cache),
                  let data = try? Data(contentsOf: url) else { continue }
            if let image = UIImage(data: data), let small = Skins.thumbnail(fromImage: image, maxDimension: 160) {
                previews[key.id] = small
            } else {
                previews[key.id] = data
            }
        }
        guard !previews.isEmpty else { throw DialerThemeError.cacheEmpty }
        return Snapshot(cache: cache, regCode: code, previews: previews)
    }

    // MARK: - Applying

    static var hasBackup: Bool {
        (try? fm.contentsOfDirectory(atPath: backupDir.path).isEmpty == false) ?? false
    }

    /// Writes each chosen image onto every appearance variant of its key. The
    /// image is resized to the existing file's pixel size so the dialpad layout
    /// is preserved. Originals are backed up before the first overwrite.
    @discardableResult
    static func apply(images: [String: Data], zoom: CGFloat = 1, log: (String) -> Void = { _ in }) throws -> Int {
        guard !images.isEmpty else { return 0 }
        let cache = try locateCache(log: log)
        let code = regCode(in: cache)
        try fm.createDirectory(at: backupDir, withIntermediateDirectories: true)

        var written = 0
        for key in keys {
            guard let raw = images[key.id], let picked = UIImage(data: raw) else { continue }
            let targets = files(for: key, regCode: code, in: cache)
            guard !targets.isEmpty else { continue }
            for target in targets {
                backupIfNeeded(target, log: log)
                let size = pixelSize(of: target) ?? CGSize(width: 100, height: 100)
                let data = Skins.png(from: picked, size: size, zoom: zoom) ?? raw
                try Hotd0g.writeCreating(target.path, data)
                written += 1
            }
            log("themed key \(key.id) (\(targets.count) variant(s))")
        }
        guard written > 0 else { throw DialerThemeError.cacheEmpty }
        return written
    }

    private static func pixelSize(of url: URL) -> CGSize? {
        guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return nil }
        let scale = image.scale
        return CGSize(width: image.size.width * scale, height: image.size.height * scale)
    }

    private static func backupIfNeeded(_ file: URL, log: (String) -> Void) {
        let dest = backupDir.appendingPathComponent(file.lastPathComponent)
        guard !fm.fileExists(atPath: dest.path) else { return }
        guard let data = try? Data(contentsOf: file) else { return }
        try? data.write(to: dest, options: .atomic)
        log("backed up \(file.lastPathComponent)")
    }

    /// Restores every backed-up original key image.
    static func restore(log: (String) -> Void = { _ in }) throws {
        let cache = try locateCache(log: log)
        let backups = (try? fm.contentsOfDirectory(at: backupDir, includingPropertiesForKeys: nil,
                                                    options: [.skipsHiddenFiles])) ?? []
        guard !backups.isEmpty else { throw DialerThemeError.io(L("No dialer backup is available.")) }
        for src in backups {
            guard let data = try? Data(contentsOf: src) else { continue }
            let target = cache.appendingPathComponent(src.lastPathComponent)
            try Hotd0g.writeCreating(target.path, data)
            log("restored \(src.lastPathComponent)")
        }
    }
}
