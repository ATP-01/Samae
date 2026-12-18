// SPDX-License-Identifier: GPL-3.0-only
//
//  MobileGestaltStore.swift
//  Reads and writes the MobileGestalt capability cache through the MCM class-7
//  token (MCMExploit): mint the token, then read-modify-write the CacheExtra
//  dictionary via Hotd0g's direct-I/O fast path, verified by reading back.
//  A full device restart (power off/on) is required for changes to take effect.
//

import Foundation

enum MobileGestaltError: LocalizedError {
    case notFound, parse
    var errorDescription: String? {
        switch self {
        case .notFound: return L("MobileGestalt cache not found.")
        case .parse:    return L("MobileGestalt cache could not be parsed.")
        }
    }
}

enum MobileGestaltStore {
    static let path = MCMExploit.defaultTarget + "/" + MCMExploit.defaultRead
    private static let cacheExtraKey = "CacheExtra"

    private static func readRoot() throws -> [String: Any] {
        _ = MCMExploit.acquireAutoToken()
        guard let data = try Hotd0g.readOptional(path) else { throw MobileGestaltError.notFound }
        guard let root = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw MobileGestaltError.parse
        }
        return root
    }

    /// Current CacheExtra dictionary (empty if unreadable). Call off the main thread.
    static func cacheExtra() -> [String: Any] {
        ((try? readRoot())?[cacheExtraKey] as? [String: Any]) ?? [:]
    }

    private static func plistEqual(_ a: Any?, _ b: Any?) -> Bool {
        guard let a = a as? NSObject, let b = b as? NSObject else { return a == nil && b == nil }
        return a.isEqual(b)
    }

    /// Writes `set` and deletes `remove` in CacheExtra, then verifies by reading
    /// back. Returns true when the change persisted on disk, false when the
    /// system rejected it (e.g. iOS 27.3 beta 2+). Throws on access/IO failure.
    static func apply(set: [String: Any], remove: Set<String>, log: (String) -> Void) throws -> Bool {
        _ = MCMExploit.acquireAutoToken()
        var root = try readRoot()
        var extra = root[cacheExtraKey] as? [String: Any] ?? [:]
        for (k, v) in set { extra[k] = v }
        for k in remove { extra.removeValue(forKey: k) }
        root[cacheExtraKey] = extra
        let out = try PropertyListSerialization.data(fromPropertyList: root, format: .binary, options: 0)
        try Hotd0g.write(path, out)
        log("wrote \(out.count) bytes; +\(set.count) / -\(remove.count) keys")

        guard let back = try Hotd0g.readOptional(path),
              let rroot = try? PropertyListSerialization.propertyList(from: back, format: nil) as? [String: Any],
              let rextra = rroot[cacheExtraKey] as? [String: Any] else { return false }
        for (k, v) in set where !plistEqual(rextra[k], v) { return false }
        for k in remove where rextra[k] != nil { return false }
        return true
    }
}
