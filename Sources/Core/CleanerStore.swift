// SPDX-License-Identifier: GPL-3.0-only
//
//  CleanerStore.swift
//  Frees disk space by emptying per-app caches (Library/Caches + tmp) and the
//  system Logs folder. Sizes are measured before deletion so the UI can show
//  how much each item will free. All access goes through hotd0g.
//

import Foundation
import Darwin

struct AppCacheItem: Identifiable {
    let bundleID: String
    let displayName: String
    let container: String
    let bytes: Int64
    var id: String { container }
}

enum CleanerStore {
    private static let appContainers = "/private/var/mobile/Containers/Data/Application"
    static let logsPath = "/private/var/mobile/Library/Logs"
    private static let fm = FileManager.default
    private static let minReported: Int64 = 64 * 1024   // skip tiny caches, like WQCache

    // MARK: - Sizing

    /// Total size of the regular files under `path` (recursive).
    static func directorySize(_ path: String) -> Int64 {
        try? Hotd0g.grant(path)
        guard let en = fm.enumerator(atPath: path) else { return 0 }
        var total: Int64 = 0
        for case let sub as String in en {
            let full = path + "/" + sub
            var st = stat()
            if lstat(full, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG {
                total += Int64(st.st_size)
            }
        }
        return total
    }

    private static func cacheTargets(_ container: String) -> [String] {
        [container + "/Library/Caches", container + "/tmp"]
    }

    /// The app bundle id a data container belongs to, from its container
    /// metadata plist (`MCMMetadataIdentifier`).
    static func bundleID(forContainer path: String) -> String? {
        let meta = path + "/.com.apple.mobile_container_manager.metadata.plist"
        try? Hotd0g.grant(path)
        let data = ((try? Hotd0g.readOptional(meta)) ?? nil)
            ?? (try? Data(contentsOf: URL(fileURLWithPath: meta)))
        guard let data,
              let d = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any]
        else { return nil }
        return d["MCMMetadataIdentifier"] as? String
    }

    // MARK: - Scanning

    /// Every app data container with a non-trivial cache, largest first.
    static func scanAppCaches() -> [AppCacheItem] {
        try? Hotd0g.grant(appContainers)
        guard let uuids = try? fm.contentsOfDirectory(atPath: appContainers) else { return [] }
        var items: [AppCacheItem] = []
        for uuid in uuids {
            let container = appContainers + "/" + uuid
            try? Hotd0g.grant(container)
            let bytes = cacheTargets(container).reduce(0) { $0 + directorySize($1) }
            guard bytes >= minReported, let bid = bundleID(forContainer: container) else { continue }
            items.append(AppCacheItem(bundleID: bid,
                                      displayName: IconThemeStore.friendlyName(for: bid),
                                      container: container, bytes: bytes))
        }
        return items.sorted { $0.bytes > $1.bytes }
    }

    static func logsSize() -> Int64 { directorySize(logsPath) }

    // MARK: - Cleaning

    /// Empties one app's cache/tmp. Returns bytes freed (its measured size).
    @discardableResult
    static func cleanAppCache(_ item: AppCacheItem) -> Int64 {
        let before = cacheTargets(item.container).reduce(0) { $0 + directorySize($1) }
        for target in cacheTargets(item.container) { purgeContents(target) }
        return before
    }

    /// Empties the system Logs folder. Returns bytes freed.
    @discardableResult
    static func cleanLogs() -> Int64 {
        let before = directorySize(logsPath)
        purgeContents(logsPath)
        return before
    }

    // MARK: - Deletion helpers

    /// Removes everything inside `dir` but keeps `dir` itself.
    private static func purgeContents(_ dir: String) {
        try? Hotd0g.grant(dir)
        guard let children = try? fm.contentsOfDirectory(atPath: dir) else { return }
        for child in children { removeTree(dir + "/" + child) }
    }

    /// Recursively removes a file or directory. Uses direct unlink/rmdir — the
    /// consumed sandbox extension is process-wide, so these see the access the
    /// shim's own writes do, which FileManager does not always get.
    private static func removeTree(_ path: String) {
        var st = stat()
        guard lstat(path, &st) == 0 else { return }
        if (st.st_mode & S_IFMT) == S_IFDIR {
            try? Hotd0g.grant(path)
            if let kids = try? fm.contentsOfDirectory(atPath: path) {
                for k in kids { removeTree(path + "/" + k) }
            }
            if rmdir(path) != 0 { try? fm.removeItem(atPath: path) }
        } else {
            if unlink(path) != 0 { try? Hotd0g.remove(path) }
        }
    }
}
