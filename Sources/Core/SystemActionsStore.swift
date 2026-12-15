// SPDX-License-Identifier: GPL-3.0-only
//
//  SystemActionsStore.swift
//  One-shot system preference actions: neutralize ScreenTimeAgent, and write
//  the NanoRegistry pairing keys for watchOS compatibility. Both back up the
//  original file first so the change can be reverted.
//

import Foundation

enum SystemActionsError: LocalizedError {
    case io(String)
    case verifyFailed
    var errorDescription: String? {
        switch self {
        case .io(let s): return L("Read/write failed: ") + s
        case .verifyFailed: return L("The file could not be verified after writing.")
        }
    }
}

enum SystemActionsStore {
    private static let fm = FileManager.default
    private static let libraryRoot = "/private/var/mobile/Library"

    static let screenTimePath = "/private/var/mobile/Library/Preferences/ScreenTimeAgent.plist"
    static let nanoPath = "/private/var/mobile/Library/Preferences/com.apple.NanoRegistry.plist"

    /// NanoRegistry pairing keys that restore watchOS pairing compatibility.
    static let nanoKeys: [String: Any] = [
        "IOS_PAIRING_EOL_MIN_PAIRING_COMPATIBILITY_VERSION_CHIPIDS": "",
        "maxPairingCompatibilityVersion": 37,
        "lastRestoreIdentifier": "CD97EEB8-BCD2-486B-BC13-C384E6B916C4",
        "minPairingCompatibilityVersionWithChipID": 1,
        "lastRestoreIdentifier_state": 0,
        "AdvertisingIdentifierSeed": "85E70251-1960-4DA0-A321-B68AC118FAB5",
        "minPairingCompatibilityVersion": 1,
    ]

    // MARK: - Backup store (app Documents)

    private static var backupDir: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Samae/SystemActionsBackup", isDirectory: true)
    }
    private static func backupURL(_ name: String) -> URL { backupDir.appendingPathComponent(name) }
    private static func absentMarkerURL(_ name: String) -> URL {
        backupDir.appendingPathComponent(name + ".was-absent")
    }

    static func hasBackup(_ name: String) -> Bool {
        fm.fileExists(atPath: backupURL(name).path) || fm.fileExists(atPath: absentMarkerURL(name).path)
    }

    /// Saves the current file (or an absent-marker) once, before the first edit.
    private static func backupOnce(path: String, name: String) throws {
        guard !hasBackup(name) else { return }
        try? fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path)) {
            try? data.write(to: backupURL(name))
        } else {
            try? Data().write(to: absentMarkerURL(name))
        }
    }

    // MARK: - Write helpers

    private static func writePlist(_ dict: [String: Any], to path: String) throws {
        try Hotd0g.grant(libraryRoot)
        guard let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0) else {
            throw SystemActionsError.io("encode plist")
        }
        let url = URL(fileURLWithPath: path)
        do { try data.write(to: url) }
        catch { throw SystemActionsError.io(error.localizedDescription) }
        guard let check = try? Data(contentsOf: url), check == data else {
            throw SystemActionsError.verifyFailed
        }
    }

    private static func readPlist(_ path: String) -> [String: Any] {
        try? Hotd0g.grant(libraryRoot)
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = obj as? [String: Any] else { return [:] }
        return dict
    }

    // MARK: - Actions

    /// Replaces ScreenTimeAgent.plist with an empty property list.
    static func neutralizeScreenTime() throws {
        try backupOnce(path: screenTimePath, name: "ScreenTimeAgent.plist")
        try writePlist([:], to: screenTimePath)
    }

    /// Creates or updates com.apple.NanoRegistry.plist with the pairing keys
    /// (merged into any existing content; the file is created when absent).
    static func enableWatchCompatibility() throws {
        try backupOnce(path: nanoPath, name: "com.apple.NanoRegistry.plist")
        var dict = readPlist(nanoPath)
        for (k, v) in nanoKeys { dict[k] = v }
        try writePlist(dict, to: nanoPath)
    }

    // MARK: - Restore

    private static func restore(path: String, name: String) throws {
        try Hotd0g.grant(libraryRoot)
        let url = URL(fileURLWithPath: path)
        if fm.fileExists(atPath: absentMarkerURL(name).path) {
            try? fm.removeItem(at: url)
            try? fm.removeItem(at: absentMarkerURL(name))
            return
        }
        guard let data = try? Data(contentsOf: backupURL(name)) else { return }
        do { try data.write(to: url) }
        catch { throw SystemActionsError.io(error.localizedDescription) }
        try? fm.removeItem(at: backupURL(name))
    }

    static func restoreScreenTime() throws { try restore(path: screenTimePath, name: "ScreenTimeAgent.plist") }
    static func restoreWatchCompatibility() throws { try restore(path: nanoPath, name: "com.apple.NanoRegistry.plist") }
}
