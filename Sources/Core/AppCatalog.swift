// SPDX-License-Identifier: GPL-3.0-only
//
//  AppCatalog.swift
//  Installed-app info from the LaunchServices CoreServicesStore (CSStore), read
//  through Samae's own Hotd0g access. Replaces LSApplicationWorkspace, which
//  iOS 27 returns nothing from for a sandboxed app.
//

import Foundation

enum AppCatalog {
    struct Entry {
        let bundleID: String
        let name: String
        let containerUUID: String?   // the app's *bundle* container UUID
    }

    private static let lock = NSLock()
    private static var cache: [Entry]?

    /// Every user app from the LaunchServices store. Empty when the store can't
    /// be located/read. Caches the first successful read. Call off the main
    /// thread — locating the store can take a moment.
    static func entries() -> [Entry] {
        lock.lock(); let cached = cache; lock.unlock()
        if let cached { return cached }
        var out: [Entry] = []
        if let apps = try? CSStore.shared.loadApps() {
            for a in apps where !a.bundleID.isEmpty {
                out.append(Entry(bundleID: a.bundleID, name: a.name,
                                 containerUUID: a.containerUUID.isEmpty ? nil : a.containerUUID))
            }
        }
        if !out.isEmpty { lock.lock(); cache = out; lock.unlock() }
        return out
    }

    /// bundleID → display name.
    static func nameByBundleID() -> [String: String] {
        Dictionary(entries().map { ($0.bundleID, $0.name) }, uniquingKeysWith: { a, _ in a })
    }

    static func name(for bundleID: String) -> String? { nameByBundleID()[bundleID] }
}
