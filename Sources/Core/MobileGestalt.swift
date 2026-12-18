// SPDX-License-Identifier: GPL-3.0-only
//
//  MobileGestalt.swift
//  MobileGestalt capability-cache keys and the iOS-version gate.
//
//  Keys are the hashed MobileGestalt identifiers written into the cache's
//  CacheExtra dictionary (from jailbreakdotparty/Erosion and huami1314/GestaltX).
//  Writing the cache works on iOS 26.0 … 27.3 beta 1 (build 24C5037i); 27.3
//  beta 2 (24C5049d) removed it, so the tool hides itself there.
//

import Foundation

struct MGTweak: Identifiable {
    let key: String
    let titleKey: String
    let detailKey: String
    /// Extra keys enabled alongside this one (e.g. Apple Intelligence needs the
    /// internal flags; Camera Control needs the graphics-tier key).
    var companions: [String] = []
    var id: String { key }
}

enum MGGroup: String, CaseIterable, Identifiable {
    case hardware = "Hardware"
    case internalFlags = "Internal"
    case eligibility = "Eligibility"
    case preferences = "Preferences"
    case ipad = "iPadOS"
    var id: String { rawValue }
}

enum MobileGestalt {
    // Hashed CacheExtra keys.
    static let island = "YlEtTtHlNesRBMal1CqRaA"
    static let aoTime = "j8/Omm6s1lsmTDFsXjsBfA"
    static let aod = "2OOJf1VhaM7NxfRok3HbWQ"
    static let aodVibrancy = "ykpu7qyhqFweVMKtxNylWA"
    static let chargeLim = "37NVydb//GP/GrhuTN+exg"
    static let bootChime = "QHxt+hGLaBPbQJbXiUJX3w"
    static let intInstall = "EqrsVvjcYDdxHBiQmGhAWw"
    static let intStorage = "LBJfwOEzExRxzlAnSuI7eg"
    static let srd = "XYlJKKkj2hztRP1NWWnhlw"
    static let appIntell = "A62OafQ85EJAiiqKn4agtg"
    static let crashDet = "HCzWusHQwZDea6nNhaKndw"
    static let pwm = "6IejgN+1Fmu5/QrZFOIeNw"
    static let appPencil = "yhHcB0iH0d1XzPO/CFd3ow"
    static let camButton = "CwvKxM2cEogD3p+HYgaW0Q"
    static let grapPefr = "oOV1jhJbdV3AddkcCg0AEA"
    static let actButton = "cT44WE1EohiwRzhsZ8xEsw"
    static let tapToWake = "yZf3GTRMGTuwSV/lD7Cagw"
    static let stageMgr = "qeaj75wk3HF4DwQ8qbIi7g"
    // String-valued keys.
    static let regionCode = "h63QSdBCiT/z0WU6rdQv6Q"
    static let regionSysconfig = "yK+xavymRGZ3xWc1tb8XDg"
    static let prodType = "h9jDsbgj7xIVeIQ8S3/X3Q"
    // iPadOS UI (Medusa capabilities).
    static let ipad = "uKc7FPnEO++lVhHWHFlGbQ"
    static let medusaFloating = "mG0AnH/Vy1veoqoLRAIgTA"
    static let medusaOverlay = "UCG5MkVahJxG1YULbbd5Bg"
    static let medusaPinned = "ZYqko/XM5zD3XBfN5RmaXA"
    static let medusaPIP = "nVh/gwNpy7Jv1NOk00CMrw"

    static func tweaks(in group: MGGroup) -> [MGTweak] {
        switch group {
        case .hardware:
            return [
                MGTweak(key: island, titleKey: "Dynamic Island", detailKey: "Enable the Dynamic Island UI."),
                MGTweak(key: aod, titleKey: "Always-On Display", detailKey: "Enable Always-On Display.", companions: [aoTime]),
                MGTweak(key: aodVibrancy, titleKey: "AOD Vibrancy", detailKey: "Enable Always-On Display vibrancy."),
                MGTweak(key: chargeLim, titleKey: "80% Charge Limit", detailKey: "Expose the 80% charge limit option."),
                MGTweak(key: bootChime, titleKey: "Boot Chime", detailKey: "Enable the startup chime."),
            ]
        case .internalFlags:
            return [
                MGTweak(key: intInstall, titleKey: "Internal Install", detailKey: "Mark the device as an internal install."),
                MGTweak(key: intStorage, titleKey: "Internal Storage", detailKey: "Mark the build as internal."),
            ]
        case .eligibility:
            return [
                MGTweak(key: srd, titleKey: "SRD UI", detailKey: "Expose Security Research Device UI."),
                MGTweak(key: appIntell, titleKey: "Apple Intelligence", detailKey: "Enable Apple Intelligence (also sets the internal flags).", companions: [intStorage, intInstall]),
            ]
        case .preferences:
            return [
                MGTweak(key: crashDet, titleKey: "Crash Detection", detailKey: "Enable Crash Detection (Collision SOS)."),
                MGTweak(key: pwm, titleKey: "Pulse Width Modulation", detailKey: "Enable pulse-width maximization."),
                MGTweak(key: appPencil, titleKey: "Apple Pencil", detailKey: "Enable Apple Pencil support."),
                MGTweak(key: camButton, titleKey: "Camera Control", detailKey: "Enable the Camera Control button.", companions: [grapPefr]),
                MGTweak(key: actButton, titleKey: "Action Button", detailKey: "Enable the Action Button."),
                MGTweak(key: tapToWake, titleKey: "Tap to Wake", detailKey: "Enable tap to wake."),
            ]
        case .ipad:
            return [
                MGTweak(key: stageMgr, titleKey: "Stage Manager", detailKey: "Enable Stage Manager (enhanced multitasking)."),
                MGTweak(key: ipad, titleKey: "Enable iPadOS UI",
                        detailKey: "Switch the interface toward iPadOS (Medusa capabilities).",
                        companions: [medusaFloating, medusaOverlay, medusaPinned, medusaPIP, stageMgr]),
            ]
        }
    }

    /// Product-type identifiers offered for spoofing ("" = off).
    static let productTypes = [
        "iPhone16,1", "iPhone16,2",
        "iPhone17,1", "iPhone17,2", "iPhone17,3", "iPhone17,4",
        "iPhone18,1", "iPhone18,2", "iPhone18,3", "iPhone18,4",
        "iPhone19,2", "iPhone19,3", "iPhone19,4",
        "iPad14,3", "iPad14,4", "iPad16,3", "iPad16,4",
    ]

    /// Every key this tool manages (so Apply can remove the ones left off).
    static let managedKeys: Set<String> = {
        var s = Set<String>()
        for g in MGGroup.allCases {
            for t in tweaks(in: g) { s.insert(t.key); s.formUnion(t.companions) }
        }
        s.insert(regionCode); s.insert(regionSysconfig); s.insert(prodType)
        return s
    }()
}

/// iOS-version / build gate for the MobileGestalt tool.
enum MGCompat {
    static var osBuild: String {
        var size = 0
        guard sysctlbyname("kern.osversion", nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.osversion", &buf, &size, nil, 0) == 0 else { return "" }
        return String(cString: buf)
    }

    /// Digits after the first letter of a build, e.g. "24C5037i" -> 5037.
    private static func coreNumber(_ b: String) -> Int {
        guard let li = b.firstIndex(where: { $0.isLetter }) else { return 0 }
        let after = b[b.index(after: li)...]
        return Int(after.prefix(while: { $0.isNumber })) ?? 0
    }

    /// Digits plus the first letter, e.g. "24C5037i" -> "24C".
    private static func train(_ b: String) -> String {
        guard let li = b.firstIndex(where: { $0.isLetter }) else { return b }
        return String(b[...li])
    }

    /// True on iOS 26.0 … 27.3 beta 1. 27.3 beta 2 (24C5049d) removed the write.
    static var isSupported: Bool {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        guard v.majorVersion >= 26, v.majorVersion <= 27 else { return false }
        if v.majorVersion == 27, v.minorVersion > 3 { return false }
        if v.majorVersion == 27, v.minorVersion == 3 {
            let b = osBuild
            if train(b) == "24C" { return coreNumber(b) <= 5037 }   // <= beta 1
            return false
        }
        return true
    }
}
