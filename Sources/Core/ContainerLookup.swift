// SPDX-License-Identifier: GPL-3.0-only
//
//  ContainerLookup.swift
//  One place for resolving app data containers, app-group containers and
//  bundle directories by bundle identifier — the same robust metadata/xattr
//  method the Cleaner uses. All reads go through Hotd0g; callers get absolute
//  paths they can grant and read. Grant the relevant root before matching;
//  these helpers grant each child container as they go.
//

import Foundation
import Darwin

enum ContainerLookup {
    static let dataRoot = "/private/var/mobile/Containers/Data/Application"
    static let appGroupRoot = "/private/var/mobile/Containers/Shared/AppGroup"
    static let bundleRoot = "/private/var/containers/Bundle/Application"

    // MARK: - Identity

    /// The identifier a container records for itself — the app bundle id for a
    /// data container, the group id for an app-group container. Reads the
    /// metadata plist, then the containermanager identity xattr, then any
    /// reverse-DNS token in the xattr blob, so even a UUID-only container
    /// resolves. The container must have been granted first.
    static func identity(of container: String) -> String? {
        let meta = container + "/.com.apple.mobile_container_manager.metadata.plist"
        if let data = try? Hotd0g.readOptional(meta),
           let d = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
           let bid = d["MCMMetadataIdentifier"] as? String, bid.contains(".") {
            return bid
        }
        let attr = "com.apple.containermanager.identity"
        let len = getxattr(container, attr, nil, 0, 0, 0)
        guard len > 0 else { return nil }
        var buf = [UInt8](repeating: 0, count: len)
        guard getxattr(container, attr, &buf, len, 0, 0) == len else { return nil }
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

    /// First reverse-DNS identifier in a blob, skipping the container-manager's
    /// own keys, so the xattr's embedded app id is what comes back.
    static func firstReverseDNS(in text: String) -> String? {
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

    // MARK: - Forward lookups

    /// Installed bundle ids, used to recognise a container from its Preferences
    /// plists when the metadata plist can't be read (the App Caches method).
    static func knownInstalledIDs() -> Set<String> {
        Set(AppCatalog.nameByBundleID().keys).union(IconThemeStore.displayNameMap().keys)
    }

    /// Whether `container` belongs to `bundleID`. Checks the app's own
    /// Preferences plist directly — reliable even when the container metadata
    /// plist is unreadable — then falls back to the shared App Caches resolver.
    static func matches(container: String, bundleID: String, known: Set<String>) -> Bool {
        var st = stat()
        if lstat(container + "/Library/Preferences/\(bundleID).plist", &st) == 0 { return true }
        return CleanerStore.bundleID(forContainer: container, known: known) == bundleID
    }

    /// The data container for an app, or nil. Resolves it the same way App
    /// Caches does, so it works even when the container metadata plist is
    /// unreadable. Grants the Containers parent once, then the root and each
    /// child.
    static func dataContainer(forApp bundleID: String) -> String? {
        try? Hotd0g.grant("/private/var/mobile/Containers")
        try? Hotd0g.grant(dataRoot)
        let fm = FileManager.default
        guard let uuids = try? fm.contentsOfDirectory(atPath: dataRoot) else { return nil }
        let known = knownInstalledIDs()
        for uuid in uuids {
            let container = dataRoot + "/" + uuid
            try? Hotd0g.grant(container)
            if matches(container: container, bundleID: bundleID, known: known) { return container }
        }
        return nil
    }

    /// The `.app` directory for an app — used to read its entitlements. Tries
    /// the LaunchServices bundle-container UUID first, then matches each
    /// container's Info.plist CFBundleIdentifier.
    static func bundleDirectory(forApp bundleID: String, hintUUID: String? = nil) -> String? {
        try? Hotd0g.grant(bundleRoot)
        let fm = FileManager.default
        func appInside(_ container: String) -> String? {
            try? Hotd0g.grant(container)
            guard let entries = try? fm.contentsOfDirectory(atPath: container) else { return nil }
            let apps = entries.filter { $0.hasSuffix(".app") }
            guard !apps.isEmpty else { return nil }
            for name in apps {
                let appDir = container + "/" + name
                if let data = try? Hotd0g.readOptional(appDir + "/Info.plist"),
                   let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
                   let bid = plist["CFBundleIdentifier"] as? String,
                   bid.caseInsensitiveCompare(bundleID) == .orderedSame {
                    return appDir
                }
            }
            return apps.count == 1 ? container + "/" + apps[0] : nil
        }
        if let hintUUID, let hit = appInside(bundleRoot + "/" + hintUUID) { return hit }
        guard let uuids = try? fm.contentsOfDirectory(atPath: bundleRoot) else { return nil }
        for uuid in uuids {
            if let hit = appInside(bundleRoot + "/" + uuid) { return hit }
        }
        return nil
    }

    /// The app-group identifiers an app is entitled to, read from its bundle's
    /// `archived-expanded-entitlements.xcent` (present for App Store apps).
    /// Empty when the file is absent (many sideloaded apps) or has no groups.
    static func appGroupIdentifiers(forApp bundleID: String, hintUUID: String? = nil) -> [String] {
        guard let appDir = bundleDirectory(forApp: bundleID, hintUUID: hintUUID) else { return [] }
        let xcent = appDir + "/archived-expanded-entitlements.xcent"
        guard let data = try? Hotd0g.readOptional(xcent),
              let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let groups = plist["com.apple.security.application-groups"] as? [String] else { return [] }
        return groups
    }

    /// The app-group containers an app can reach, resolved from its entitled
    /// group ids to the matching containers under Shared/AppGroup. Each result
    /// pairs the group id with its absolute container path.
    static func appGroupContainers(forApp bundleID: String, hintUUID: String? = nil) -> [(group: String, path: String)] {
        let wanted = Set(appGroupIdentifiers(forApp: bundleID, hintUUID: hintUUID))
        guard !wanted.isEmpty else { return [] }
        try? Hotd0g.grant("/private/var/mobile/Containers")
        try? Hotd0g.grant(appGroupRoot)
        let fm = FileManager.default
        guard let uuids = try? fm.contentsOfDirectory(atPath: appGroupRoot) else { return [] }
        var out: [(group: String, path: String)] = []
        for uuid in uuids {
            let container = appGroupRoot + "/" + uuid
            try? Hotd0g.grant(container)
            if let id = CleanerStore.bundleID(forContainer: container, known: wanted), wanted.contains(id) {
                out.append((id, container))
            }
        }
        return out
    }
}
