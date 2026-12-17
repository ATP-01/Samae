// SPDX-License-Identifier: GPL-3.0-only
//
//  CleanerStore.swift
//  Frees disk space by emptying per-app caches (Library/Caches + tmp) and the
//  system Logs folder. Sizes are measured before deletion so the UI can show
//  how much each item will free. All access goes through hotd0g.
//

import Foundation
import Darwin

/// Which container family a cache belongs to.
enum CacheKind: String, CaseIterable {
    case appData, appGroups, extensions

    var title: String {
        switch self {
        case .appData: return L("App Data")
        case .appGroups: return L("App Groups")
        case .extensions: return L("Extensions")
        }
    }
    var root: String {
        switch self {
        case .appData: return "/private/var/mobile/Containers/Data/Application"
        case .appGroups: return "/private/var/mobile/Containers/Shared/AppGroup"
        case .extensions: return "/private/var/mobile/Containers/Data/PluginKitPlugin"
        }
    }
    func targets(_ container: String) -> [String] {
        switch self {
        case .appData, .extensions: return [container + "/Library/Caches", container + "/tmp"]
        case .appGroups: return [container + "/Library/Caches"]
        }
    }
}

struct AppCacheItem: Identifiable {
    let kind: CacheKind
    let bundleID: String
    let displayName: String
    let container: String
    let bytes: Int64
    var id: String { container }
}

enum CleanerStore {
    static let logsPath = "/private/var/mobile/Library/Logs"
    private static let fm = FileManager.default
    private static let minReported: Int64 = 64 * 1024   // skip tiny caches, like WQCache

    // MARK: - Sizing

    /// Total size of the regular files under `path` (recursive). The caller is
    /// responsible for granting access first (one grant covers the subtree).
    static func directorySize(_ path: String) -> Int64 {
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

    /// The app bundle id a data container belongs to. First the container's own
    /// recorded identity read straight from disk (authoritative, and works even
    /// for apps LaunchServices doesn\'t list); then the app\'s own
    /// `Library/Preferences/<bundleid>.plist` matched against installed ids, then
    /// the longest non-Apple reverse-DNS plist name. The caller grants the
    /// container first, so the on-disk reads succeed here.
    static func bundleID(forContainer path: String, known: Set<String>) -> String? {
        if let id = containerIdentity(path) { return id }
        let prefs = path + "/Library/Preferences"
        if let names = try? fm.contentsOfDirectory(atPath: prefs) {
            let stems = names.filter { $0.hasSuffix(".plist") }.map { String($0.dropLast(6)) }
            if let hit = stems.first(where: { known.contains($0) }) { return hit }
            if let guess = stems.filter({ $0.contains(".") && !$0.hasPrefix("com.apple.") })
                                .max(by: { $0.count < $1.count }) { return guess }
        }
        return nil
    }

    /// The bundle id a data container records for itself: the container metadata
    /// plist (`MCMMetadataIdentifier`), then the `containermanager.identity`
    /// xattr. Both name the owning app directly, so a UUID-only container still
    /// resolves. Requires the container to have been granted already.
    private static func containerIdentity(_ path: String) -> String? {
        let meta = path + "/.com.apple.mobile_container_manager.metadata.plist"
        if let data = ((try? Hotd0g.readOptional(meta)) ?? nil),
           let d = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
           let bid = d["MCMMetadataIdentifier"] as? String, bid.contains(".") {
            return bid
        }
        let attr = "com.apple.containermanager.identity"
        let len = getxattr(path, attr, nil, 0, 0, 0)
        guard len > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: len)
        guard getxattr(path, attr, &buf, len, 0, 0) == len else { return nil }
        let data = Data(buf)
        if let d = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
           let bid = d["MCMMetadataIdentifier"] as? String, bid.contains(".") {
            return bid
        }
        if let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .ascii) {
            return firstReverseDNS(in: text)
        }
        return nil
    }

    /// First reverse-DNS identifier in a blob, skipping the container-manager\'s
    /// own keys, so the xattr\'s embedded app id is what comes back.
    private static func firstReverseDNS(in text: String) -> String? {
        guard let re = try? NSRegularExpression(
            pattern: "[A-Za-z][A-Za-z0-9-]*(?:[.][A-Za-z0-9_-]+)+") else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        for m in re.matches(in: text, options: [], range: range) {
            guard let r = Range(m.range, in: text) else { continue }
            let tok = String(text[r])
            if tok.hasPrefix("com.apple.containermanager") || tok.contains("mobile_container") { continue }
            return tok
        }
        return nil
    }

    // MARK: - Scanning

    /// Every container with a non-trivial cache, grouped by kind, largest first.
    // MARK: - Friendly naming

    /// Big-name apps whose preference/group domains don't match (or aren't) their
    /// installed bundle id, where vendor-matching against installed apps can miss.
    private static let curatedVendor: [String: String] = [
        "com.instagram": "Instagram", "com.burbn": "Instagram",
        "com.facebook": "Facebook", "com.atebits": "X",
        "com.google": "Google", "com.github": "GitHub",
        "com.ihoment": "Govee", "com.teslamotors": "Tesla",
        "com.outsystems": "OutSystems", "net.whatsapp": "WhatsApp",
        "com.toyopagroup": "Snapchat", "com.zhiliaoapp": "TikTok",
        "ph.telegra": "Telegram",
    ]

    private static func vendorPrefix(_ bid: String) -> String {
        let p = bid.split(separator: ".")
        return p.count >= 2 ? p.prefix(2).joined(separator: ".") : bid
    }

    /// Pulls the first reverse-DNS run out of a messy preference/group domain and
    /// strips wrapper prefixes (group., FBPreferencesKit_). Returns nil if there
    /// is no reverse-DNS token (e.g. a bare UUID-named plist).
    private static func normalizedBundleID(_ raw: String) -> String? {
        var t = raw
        if t.hasPrefix("group.") { t = String(t.dropFirst(6)) }
        if let r = t.range(of: "FBPreferencesKit_") { t = String(t[r.upperBound...]) }
        let pattern = "[A-Za-z][A-Za-z0-9_-]*(?:[.][A-Za-z0-9_@-]+)+"
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(t.startIndex..., in: t)
        guard let m = re.firstMatch(in: t, options: [], range: range),
              let rr = Range(m.range, in: t) else { return nil }
        return String(t[rr])
    }

    /// Best human name for a container, given its raw id and the installed-app
    /// indexes: exact/sub-domain match against installed apps (longest prefix
    /// first), then a single-app vendor match, then a curated map, then a
    /// prettified fallback.
    static func resolveName(rawID: String?, uuid: String, kind: CacheKind,
                            lsNames: [String: String], vendorIndex: [String: String]) -> String {
        guard let raw = rawID, let norm = normalizedBundleID(raw) else {
            return (kind == .appGroups ? "Group " : "App ") + uuid.prefix(8)
        }
        let labels = norm.split(separator: ".").map(String.init)
        var depth = min(labels.count, 4)
        while depth >= 2 {
            let prefix = labels.prefix(depth).joined(separator: ".")
            if let n = lsNames[prefix] { return n }
            if let n = lsNames.first(where: { $0.key == prefix || $0.key.hasPrefix(prefix + ".") })?.value { return n }
            depth -= 1
        }
        let vendor = vendorPrefix(norm)
        if let n = vendorIndex[vendor] { return n }
        if let n = curatedVendor[vendor] ?? curatedVendor[norm] { return n }
        return IconThemeStore.friendlyName(for: norm)
    }

    static func scanAppCaches(progress: (Int, Int) -> Void = { _, _ in },
                              log: (String) -> Void = { SamaeLog.shared.append("[cleaner] " + $0) }) -> [AppCacheItem] {
        let lsByUUID = AppCatalog.bundleIDByContainerUUID()
        let lsNames = AppCatalog.nameByBundleID()
        let known = Set(IconThemeStore.displayNameMap().keys).union(lsNames.keys)
        // Vendor (first two labels) → app name, only for vendors with a single
        // installed app, so a generic vendor can't mislabel an unknown container.
        var vCount: [String: Int] = [:]
        var vName: [String: String] = [:]
        for (bid, nm) in lsNames {
            let v = vendorPrefix(bid)
            vCount[v, default: 0] += 1
            if vName[v] == nil { vName[v] = nm }
        }
        var vendorIndex: [String: String] = [:]
        for (v, c) in vCount where c == 1 { vendorIndex[v] = vName[v] }
        log("LaunchServices mapped \(lsByUUID.count) container(s)")

        // Grant the Containers parent once: a single subtree grant covers
        // Data/Application, Shared/AppGroup and Data/PluginKitPlugin, which the
        // deeper per-root inode walk can miss.
        try? Hotd0g.grant("/private/var/mobile/Containers")

        // Pre-list every container first so the total is known up front and the
        // caller can show a determinate progress bar.
        var plan: [(kind: CacheKind, uuid: String)] = []
        for kind in CacheKind.allCases {
            try? Hotd0g.grant(kind.root)
            guard let uuids = try? fm.contentsOfDirectory(atPath: kind.root) else {
                log("\(kind.rawValue): could not list \(kind.root)"); continue
            }
            log("\(kind.rawValue): \(uuids.count) containers")
            for uuid in uuids { plan.append((kind, uuid)) }
        }
        let total = plan.count
        var done = 0
        progress(done, total)

        var items: [AppCacheItem] = []
        for entry in plan {
            let kind = entry.kind
            let container = kind.root + "/" + entry.uuid
            try? Hotd0g.grant(container)   // one grant covers the subtree
            let bytes = kind.targets(container).reduce(0) { $0 + directorySize($1) }
            done += 1
            progress(done, total)
            guard bytes >= minReported else { continue }
            let rawID = lsByUUID[entry.uuid] ?? bundleID(forContainer: container, known: known)
            let name = resolveName(rawID: rawID, uuid: entry.uuid, kind: kind,
                                   lsNames: lsNames, vendorIndex: vendorIndex)
            items.append(AppCacheItem(kind: kind, bundleID: rawID ?? entry.uuid,
                                      displayName: name, container: container, bytes: bytes))
        }
        log("found \(items.count) item(s) with cache ≥ 64 KB")
        return items.sorted { $0.bytes > $1.bytes }
    }

    static func logsSize() -> Int64 {
        try? Hotd0g.grant(logsPath)
        return directorySize(logsPath)
    }

    // MARK: - Cleaning

    /// Empties one app's cache/tmp. Returns bytes freed (its measured size).
    @discardableResult
    static func cleanAppCache(_ item: AppCacheItem) -> Int64 {
        try? Hotd0g.grant(item.container)
        let targets = item.kind.targets(item.container)
        let before = targets.reduce(0) { $0 + directorySize($1) }
        for target in targets { purgeContents(target) }
        return before
    }

    /// Empties the system Logs folder. Returns bytes freed.
    @discardableResult
    static func cleanLogs() -> Int64 {
        try? Hotd0g.grant(logsPath)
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
