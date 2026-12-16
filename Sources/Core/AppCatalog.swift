// SPDX-License-Identifier: GPL-3.0-only
//
//  AppCatalog.swift
//  Installed-app catalog read from LaunchServices (LSApplicationWorkspace /
//  LSApplicationProxy) via the Objective-C runtime. Gives display names for the
//  icon themer and maps data-container UUIDs to bundle ids for the cleaner,
//  without touching the protected container metadata plist.
//

import Foundation
import ObjectiveC

enum AppCatalog {
    struct Entry {
        let bundleID: String
        let name: String
        let containerUUID: String?   // last path component of the data container
    }

    private static var cache: [Entry]?

    /// All installed apps from LaunchServices. Empty when the private API yields
    /// nothing (e.g. a build without the required entitlement).
    static func entries() -> [Entry] {
        if let cached = cache { return cached }
        var result: [Entry] = []
        if let cls = objc_getClass("LSApplicationWorkspace") as? NSObject.Type,
           let ws = cls.perform(Selector(("defaultWorkspace")))?.takeUnretainedValue() as? NSObject {
            var proxies: [NSObject] = []
            for listSel in ["allInstalledApplications", "allApplications"] {
                if let arr = ws.perform(Selector((listSel)))?.takeUnretainedValue() as? [NSObject], !arr.isEmpty {
                    proxies = arr; break
                }
            }
            for proxy in proxies {
                guard let bid = string(proxy, "bundleIdentifier") ?? string(proxy, "applicationIdentifier")
                else { continue }
                let name = string(proxy, "localizedName") ?? string(proxy, "localizedShortName") ?? bid
                var uuid: String?
                for urlSel in ["dataContainerURL", "containerURL"] {
                    if let url = proxy.perform(Selector((urlSel)))?.takeUnretainedValue() as? URL {
                        uuid = url.lastPathComponent; break
                    }
                }
                result.append(Entry(bundleID: bid, name: name, containerUUID: uuid))
            }
        }
        cache = result
        return result
    }

    private static func string(_ obj: NSObject, _ selName: String) -> String? {
        let sel = Selector((selName))
        guard obj.responds(to: sel),
              let s = obj.perform(sel)?.takeUnretainedValue() as? String, !s.isEmpty
        else { return nil }
        return s
    }

    /// bundleID → display name.
    static func nameByBundleID() -> [String: String] {
        Dictionary(entries().map { ($0.bundleID, $0.name) }, uniquingKeysWith: { a, _ in a })
    }

    /// data-container UUID → bundleID.
    static func bundleIDByContainerUUID() -> [String: String] {
        var map: [String: String] = [:]
        for e in entries() where e.containerUUID != nil { map[e.containerUUID!] = e.bundleID }
        return map
    }

    static func name(for bundleID: String) -> String? { nameByBundleID()[bundleID] }
}
