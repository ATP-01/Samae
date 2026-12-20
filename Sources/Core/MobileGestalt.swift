// SPDX-License-Identifier: GPL-3.0-only
//
//  MobileGestalt.swift
//  MobileGestalt capability-cache keys and the iOS-version gate.
//
//  Keys sourced from huami1314/GestaltX (public mappings cross-checked
//  against MGKeys, Nugget and mond) and jailbreakdotparty/Erosion. Writing
//  works on iOS 26.0 … 27.3 beta 1 (build 24C5037i); 27.3 beta 2 (24C5049d)
//  removed it, so the tool hides itself there.
//

import Foundation

struct MGTweak: Identifiable {
    let key: String
    let titleKey: String
    let detailKey: String
    /// Extra keys enabled alongside this one (e.g. Apple Intelligence also
    /// needs the internal flags, Camera Control the graphics-tier key).
    var companions: [String] = []
    /// Custom value for keys that don't flip on with a plain 1.
    var value: Any = NSNumber(value: 1)
    /// Mark experimental or possibly disruptive edits for extra UI warnings.
    var caution: Bool = false
    var id: String { key }
}

enum MGGroup: String, CaseIterable, Identifiable {
    case display = "Display"
    case device = "Device"
    case intelligence = "Intelligence"
    case ipad = "iPadOS"
    case advanced = "Advanced"
    var id: String { rawValue }
}

enum MobileGestalt {
    // MARK: - Display
    static let island = "YlEtTtHlNesRBMal1CqRaA"
    static let aod = "2OOJf1VhaM7NxfRok3HbWQ"
    static let aoTime = "j8/Omm6s1lsmTDFsXjsBfA"
    static let aodVibrancy = "ykpu7qyhqFweVMKtxNylWA"
    static let aodHighLum = "7brdL5xrEUWnlF9C0kdg5A"
    static let aodFlipbook = "aoJSd/MXk7M40NgXTM6x+g"
    static let aodFlipbookCount = "qqrspu7CpuPdZwSDxNY+Fg"
    static let parallax = "mmu76v66k1dAtghToInT8g"
    static let hdrPhoto = "a1r7npIrhXsZ7SmKRKC1eA"
    static let pwm = "6IejgN+1Fmu5/QrZFOIeNw"
    static let displayPort = "CoWnN4xo783YGn4wLrUatA"
    static let liquidGlass = "SAGvsp6O6kAQ4fEfDJpC4Q"

    // MARK: - Device
    static let bootChime = "QHxt+hGLaBPbQJbXiUJX3w"
    static let chargeLim = "37NVydb//GP/GrhuTN+exg"
    static let tapToWake = "yZf3GTRMGTuwSV/lD7Cagw"
    static let camButton = "CwvKxM2cEogD3p+HYgaW0Q"
    static let grapPefr = "oOV1jhJbdV3AddkcCg0AEA"
    static let actButton = "cT44WE1EohiwRzhsZ8xEsw"
    static let crashDet = "HCzWusHQwZDea6nNhaKndw"
    static let audioMix = "aVL5GE3tx0LSCI/ErfrJGA"
    static let spatialFT = "/EVOCjM/Nmb2roP5ebtEFA"

    // MARK: - Intelligence
    static let appIntell = "A62OafQ85EJAiiqKn4agtg"
    static let siriMode = "a3n5T9sFtlyQ74NEp9ESxg"
    static let siriOnDevice = "K/R1GfGfCkXvEhaPS2Vrng"
    static let audioIntell = "rb2tKZxlj0Gm2tBmUQSLqQ"
    static let personalXl8 = "M1n2sAqf33NAOgZRGxQYBA"
    static let photosCleanUp = "XNCjqOupLM/S8fNyxRNQTA"
    static let handwriting = "YgYIIViDt1kgzyIsIV61vA"
    static let heySiriAL = "TusANsf9Lfe3P/9fIXXSrQ"

    // MARK: - iPadOS
    static let appPencil = "yhHcB0iH0d1XzPO/CFd3ow"
    static let stageMgr = "qeaj75wk3HF4DwQ8qbIi7g"
    static let ipadApps = "9MZ5AdH43csAUajl/dU+IQ"
    static let ipad = "uKc7FPnEO++lVhHWHFlGbQ"
    static let medusaFloating = "mG0AnH/Vy1veoqoLRAIgTA"
    static let medusaOverlay = "UCG5MkVahJxG1YULbbd5Bg"
    static let medusaPinned = "ZYqko/XM5zD3XBfN5RmaXA"
    static let medusaPIP = "nVh/gwNpy7Jv1NOk00CMrw"

    // MARK: - Advanced
    static let intInstall = "EqrsVvjcYDdxHBiQmGhAWw"
    static let intStorage = "LBJfwOEzExRxzlAnSuI7eg"
    static let srd = "XYlJKKkj2hztRP1NWWnhlw"
    static let internalSettings = "Oji6HRoPi7rH7HPdWVakuw"
    static let storeDemoMode = "aadL+4GFBDe6DdsUD2HGGw"

    // MARK: - String-valued keys
    static let regionCode = "h63QSdBCiT/z0WU6rdQv6Q"
    static let regionSysconfig = "yK+xavymRGZ3xWc1tb8XDg"
    static let prodType = "h9jDsbgj7xIVeIQ8S3/X3Q"
    static let artwork = "oPeik/9e8lQWMszEjbPzng"            // ArtworkTraits (nested dict)
    static let deviceClass = "+3Uf0Pm5F8Xy7Onyvko0vA"       // DeviceClass (read-only gate)
    static let artworkSubTypeKey = "ArtworkDeviceSubType"   // nested inside ArtworkTraits

    /// Device "subtype" (ArtworkDeviceSubType — the screen's point height)
    /// written into the ArtworkTraits dictionary to spoof the device's artwork,
    /// e.g. to relocate the Dynamic Island. iPhone only.
    struct SubtypePreset: Identifiable { let id: Int; let label: String; let minMajor: Int }
    static let subtypePresets: [SubtypePreset] = [
        SubtypePreset(id: 2436, label: "iPhone 14 Pro", minMajor: 0),
        SubtypePreset(id: 2796, label: "iPhone 14 Pro Max", minMajor: 0),
        SubtypePreset(id: 2976, label: "iPhone 15 Pro Max", minMajor: 0),
        SubtypePreset(id: 2622, label: "iPhone 16 Pro", minMajor: 18),
        SubtypePreset(id: 2868, label: "iPhone 16 Pro Max", minMajor: 18),
        SubtypePreset(id: 2736, label: "iPhone Air", minMajor: 26),
        SubtypePreset(id: 2670, label: "iPhone 18 Pro Max", minMajor: 27),
    ]
    static let modelNumber = "D0cJ8r7U5zve6uA6QbOiLA"
    static let hwModel = "2/Q5f5zB6Zyq5NLRO8IZzA"
    static let cpuModel = "5pYKlGnYYBzGvAlIU8RjEQ"
    static let regulatory = "97JDvERpVwO+GHtthIh7hA"
    static let productVersion = "qNNddlUK+B/YlooNoymwgA"
    static let buildVersion = "mZfUC7qo4pURNhyMHZ62RQ"
    static let humanVersion = "ToLFRidm+eJGWnpw6W4Wwg"
    static let genModel = "I3lidq+FVH2CeOi/ARa0tg"

    /// Plaintext MobileGestalt key name for each curated hash, used to read the
    /// LIVE value via MGCopyAnswer (reflects hardware defaults and applied
    /// overrides, and survives a reboot — unlike a bare CacheExtra lookup).
    static let keyNames: [String: String] = [
        island: "DeviceSupportsDynamicIsland",
        aod: "DeviceSupportsAlwaysOnDisplay",
        aoTime: "DeviceSupportsAlwaysOnTime",
        aodVibrancy: "DeviceSupportsAODVibrancy",
        aodHighLum: "DeviceSupportsHighLuminanceAlwaysOnDisplay",
        aodFlipbook: "DeviceSupportsAlwaysOnDisplayFlipbook",
        aodFlipbookCount: "MaximumFlipbookCount",
        parallax: "UIParallaxCapability",
        hdrPhoto: "DeviceSupportsHDRPhotoDisplay",
        pwm: "DeviceSupportsPulseWidthMaximization",
        displayPort: "DeviceSupportsDisplayPort",
        liquidGlass: "IsSolariumLowPerformanceDevice",
        bootChime: "DeviceSupportsBootChime",
        chargeLim: "DeviceSupports80ChargeLimit",
        tapToWake: "DeviceSupportsTapToWake",
        camButton: "CameraButtonCapability",
        actButton: "RingerButtonCapability",
        crashDet: "DeviceSupportsCollisionSOS",
        audioMix: "DeviceSupportsAudioMix",
        spatialFT: "DeviceSupportsSpatialFaceTimeAudioPlayback",
        appIntell: "DeviceSupportsGenerativeModelSystems",
        siriMode: "SiriMode",
        siriOnDevice: "DeviceSupportsSiriUnderstandingOnDevice",
        audioIntell: "DeviceSupportsAudioIntelligence",
        personalXl8: "DeviceSupportsPersonalTranslator",
        photosCleanUp: "DeviceSupportsPhotosInpainting",
        handwriting: "DeviceSupportsHandwritingSynthesisModel",
        heySiriAL: "DeviceSupportsAlwaysListeningHeySiri",
        genModel: "generative-model-systems",
        appPencil: "DeviceSupportsApplePencil",
        stageMgr: "DeviceSupportsEnhancedMultitasking",
        ipadApps: "SupportedDeviceFamilies",
        ipad: "ipad",
        intInstall: "apple-internal-install",
        intStorage: "InternalBuild",
        srd: "ResearchFuse",
        internalSettings: "HasInternalSettingsBundle",
        storeDemoMode: "StoreDemoMode",
    ]

    /// Live on-state for a capability. Reads the real MobileGestalt value with
    /// MGCopyAnswer when possible (so hardware defaults and applied overrides
    /// both show correctly and survive a reboot); otherwise falls back to the
    /// CacheExtra override this app wrote.
    static func liveEnabled(_ tweak: MGTweak, extra: [String: Any]) -> Bool {
        // An explicit CacheExtra override the app wrote wins, so a just-applied
        // toggle reads on immediately (before the reboot that makes it live).
        if let v = extra[tweak.key] { return valueMatches(v, tweak.value) }
        // Otherwise show the device's real state: hardware defaults and overrides
        // iOS has already merged into the live cache (this survives a reboot).
        if let name = keyNames[tweak.key], let live = MGQueryValue(name) {
            return valueMatches(live, tweak.value)
        }
        return false
    }

    /// Live on-state for a raw Experimental key (enabled == a truthy value).
    static func liveEnabledRaw(name: String, key: String, extra: [String: Any]) -> Bool {
        if let n = extra[key] as? NSNumber { return n.boolValue }
        if extra[key] != nil { return true }
        if let live = MGQueryValue(name) {
            if let n = live as? NSNumber { return n.boolValue }
            return true
        }
        return false
    }

    static func tweaks(in group: MGGroup) -> [MGTweak] {
        switch group {
        case .display:
            return [
                MGTweak(key: island, titleKey: "Dynamic Island",
                        detailKey: "Enable the Dynamic Island UI."),
                MGTweak(key: aod, titleKey: "Always-On Display",
                        detailKey: "Enable Always-On Display. May increase power use.",
                        companions: [aoTime], caution: true),
                MGTweak(key: aodVibrancy, titleKey: "AOD Vibrancy",
                        detailKey: "Adjust Always-On rendering capabilities."),
                MGTweak(key: aodHighLum, titleKey: "High-Luminance Always-On Display",
                        detailKey: "Allow Always-On Display to reach a higher brightness level."),
                MGTweak(key: aodFlipbook, titleKey: "Always-On Display Flipbook",
                        detailKey: "Enable AOD flipbook widgets on the Lock Screen."),
                MGTweak(key: aodFlipbookCount, titleKey: "AOD Flipbook Count",
                        detailKey: "Set how many AOD flipbook entries are allowed. Experimental.",
                        value: NSNumber(value: 3), caution: true),
                MGTweak(key: parallax, titleKey: "Disable Wallpaper Parallax",
                        detailKey: "Stop the wallpaper from moving with device motion.",
                        value: NSNumber(value: 0)),
                MGTweak(key: hdrPhoto, titleKey: "HDR Photo Display",
                        detailKey: "Enable true HDR rendering for photos."),
                MGTweak(key: pwm, titleKey: "Pulse Width Modulation",
                        detailKey: "Advertise PWM display support. Behavior depends on the panel.",
                        caution: true),
                MGTweak(key: displayPort, titleKey: "DisplayPort Output",
                        detailKey: "Advertise DisplayPort output. Compatible hardware still required.",
                        caution: true),
                MGTweak(key: liquidGlass, titleKey: "Liquid Glass Low-Power Rendering",
                        detailKey: "Use the low-performance rendering capability on iOS 26 and later."),
            ]
        case .device:
            return [
                MGTweak(key: bootChime, titleKey: "Boot & Shutdown Chime",
                        detailKey: "Expose the startup and shutdown sound capability."),
                MGTweak(key: chargeLim, titleKey: "80% Charge Limit",
                        detailKey: "Expose the 80% charge limit option."),
                MGTweak(key: tapToWake, titleKey: "Tap to Wake",
                        detailKey: "Expose tap-to-wake on devices where it is hidden."),
                MGTweak(key: camButton, titleKey: "Camera Control",
                        detailKey: "Show Camera Control settings. Does not add a physical button.",
                        companions: [grapPefr]),
                MGTweak(key: actButton, titleKey: "Action Button",
                        detailKey: "Show the Action Button settings page."),
                MGTweak(key: crashDet, titleKey: "Crash Detection (Collision SOS)",
                        detailKey: "Show collision detection in Emergency SOS. Hardware support still required."),
                MGTweak(key: audioMix, titleKey: "Audio Mix",
                        detailKey: "Enable the audio mix capability for supported media."),
                MGTweak(key: spatialFT, titleKey: "Spatial FaceTime Audio",
                        detailKey: "Enable spatial audio playback for FaceTime."),
            ]
        case .intelligence:
            return [
                MGTweak(key: appIntell, titleKey: "Apple Intelligence",
                        detailKey: "Enable Apple Intelligence. Needs supported hardware and region.",
                        companions: [intStorage, intInstall]),
                MGTweak(key: siriMode, titleKey: "Siri AI Mode",
                        detailKey: "Set SiriMode to 2. Experimental; downloads and availability not guaranteed.",
                        value: NSNumber(value: 2), caution: true),
                MGTweak(key: siriOnDevice, titleKey: "On-Device Siri",
                        detailKey: "Changing this may affect the Apple Intelligence Siri interface.",
                        caution: true),
                MGTweak(key: audioIntell, titleKey: "Audio Intelligence",
                        detailKey: "Advertise the iOS 27 audio intelligence capability.",
                        caution: true),
                MGTweak(key: personalXl8, titleKey: "Personal Translator",
                        detailKey: "Advertise the personal translator capability.",
                        caution: true),
                MGTweak(key: photosCleanUp, titleKey: "Photos Clean Up",
                        detailKey: "Advertise the photos inpainting (Clean Up) capability.",
                        caution: true),
                MGTweak(key: handwriting, titleKey: "Handwriting Synthesis",
                        detailKey: "Advertise the handwriting synthesis model capability.",
                        caution: true),
                MGTweak(key: heySiriAL, titleKey: "Always-Listening Hey Siri",
                        detailKey: "Advertise always-listening Hey Siri support.",
                        caution: true),
                MGTweak(key: genModel, titleKey: "Generative Model Systems",
                        detailKey: "Write DeviceSupportsGenerativeModelSystems for Apple Intelligence eligibility. iOS may still block AI on unsupported hardware.",
                        caution: true),
            ]
        case .ipad:
            return [
                MGTweak(key: appPencil, titleKey: "Apple Pencil",
                        detailKey: "Expose Apple Pencil settings. Hardware support still required."),
                MGTweak(key: stageMgr, titleKey: "Stage Manager",
                        detailKey: "Expose Stage Manager support. Layout varies by device.",
                        caution: true),
                MGTweak(key: ipadApps, titleKey: "iPad App Compatibility",
                        detailKey: "Allow iPad app compatibility types on iPhone.",
                        value: [1, 2]),
                MGTweak(key: ipad, titleKey: "Enable iPadOS UI",
                        detailKey: "Switch the interface toward iPadOS (Medusa capabilities).",
                        companions: [medusaFloating, medusaOverlay, medusaPinned, medusaPIP, stageMgr],
                        caution: true),
            ]
        case .advanced:
            return [
                MGTweak(key: intInstall, titleKey: "Apple Internal Features",
                        detailKey: "Expose internal menus. Some services may behave differently.",
                        caution: true),
                MGTweak(key: intStorage, titleKey: "Internal Build",
                        detailKey: "Changes the system-wide InternalBuild flag. Services may behave differently.",
                        caution: true),
                MGTweak(key: srd, titleKey: "Security Research Device",
                        detailKey: "Change the SRD capability flag. Does not turn the device into an Apple SRD.",
                        caution: true),
                MGTweak(key: internalSettings, titleKey: "Internal Settings Bundle",
                        detailKey: "Expose Apple's internal settings bundle.",
                        caution: true),
                MGTweak(key: storeDemoMode, titleKey: "Store Demo Mode",
                        detailKey: "Reports the device as an Apple Store demo unit. May lock Home Screen and delete web clips. Pair with demo-settings keys for full effect.",
                        caution: true),
            ]
        }
    }

    // MARK: - Region presets
    struct RegionPreset: Identifiable, Hashable {
        let id: String
        let titleKey: String
        let code: String
        let info: String
    }

    static let regionPresets: [RegionPreset] = [
        .init(id: "",   titleKey: "Keep Current",      code: "",   info: ""),
        .init(id: "US", titleKey: "United States",     code: "LL", info: "LL/A"),
        .init(id: "HK", titleKey: "Hong Kong",         code: "ZA", info: "ZA/A"),
        .init(id: "JP", titleKey: "Japan",             code: "J",  info: "J/A"),
        .init(id: "CN", titleKey: "China (Mainland)",  code: "CH", info: "CH/A"),
        .init(id: "TW", titleKey: "Taiwan",            code: "TA", info: "TA/A"),
        .init(id: "UK", titleKey: "United Kingdom",    code: "B",  info: "B/A"),
        .init(id: "CA", titleKey: "Canada",            code: "C",  info: "C/A"),
    ]

    // MARK: - ProductType identifiers
    static let productTypes = [
        "iPhone16,1", "iPhone16,2",
        "iPhone17,1", "iPhone17,2", "iPhone17,3", "iPhone17,4",
        "iPhone18,1", "iPhone18,2", "iPhone18,3", "iPhone18,4",
        "iPhone19,2", "iPhone19,3", "iPhone19,4",
        "iPad14,3", "iPad14,4", "iPad16,3", "iPad16,4",
    ]

    // MARK: - Model-number presets (A-numbers)
    struct ModelPreset: Identifiable, Hashable {
        let id: String
        let label: String
    }
    static let modelNumbers: [ModelPreset] = [
        .init(id: "",      label: "Keep Current"),
        .init(id: "A3472", label: "A3472 — iPhone 18 Pro · United States"),
        .init(id: "A3713", label: "A3713 — iPhone 18 Pro · Canada / Japan"),
        .init(id: "A3714", label: "A3714 — iPhone 18 Pro · Other regions"),
        .init(id: "A3715", label: "A3715 — iPhone 18 Pro · China mainland"),
        .init(id: "A3473", label: "A3473 — iPhone 18 Pro Max · United States"),
        .init(id: "A3716", label: "A3716 — iPhone 18 Pro Max · Canada / Japan"),
        .init(id: "A3717", label: "A3717 — iPhone 18 Pro Max · Other regions"),
        .init(id: "A3718", label: "A3718 — iPhone 18 Pro Max · China mainland"),
        .init(id: "A3260", label: "A3260 — iPhone Air · United States / Canada"),
        .init(id: "A3516", label: "A3516 — iPhone Air · Japan"),
        .init(id: "A3517", label: "A3517 — iPhone Air · Other regions"),
        .init(id: "A3518", label: "A3518 — iPhone Air · China mainland"),
    ]

    // MARK: - AI device spoof presets
    // Each sets ProductType + HardwareModel + CPUModel + Regulatory together so
    // Apple Intelligence / Siri hardware checks see a supported device.
    struct AISpoofPreset: Identifiable, Hashable {
        let id: String        // "" = Off
        let label: String
        let product: String
        let hw: String
        let cpu: String
        let reg: String
    }
    static let aiSpoofPresets: [AISpoofPreset] = [
        .init(id: "",               label: "Off",                 product: "",           hw: "",      cpu: "",      reg: ""),
        .init(id: "iPhone15Pro",    label: "iPhone 15 Pro",       product: "iPhone16,1", hw: "D83AP", cpu: "t8130", reg: "A2848"),
        .init(id: "iPhone15ProMax", label: "iPhone 15 Pro Max",   product: "iPhone16,2", hw: "D84AP", cpu: "t8130", reg: "A2849"),
        .init(id: "iPhone16Pro",    label: "iPhone 16 Pro",       product: "iPhone17,1", hw: "D93AP", cpu: "t8140", reg: "A3083"),
        .init(id: "iPhone16ProMax", label: "iPhone 16 Pro Max",   product: "iPhone17,2", hw: "D94AP", cpu: "t8140", reg: "A3084"),
    ]

    /// True when the stored value matches the tweak's enabled value. A bare
    /// key-existence check treats a present 0/false as enabled and makes the
    /// toggle disagree with the cache.
    static func isEnabled(_ tweak: MGTweak, in extra: [String: Any]) -> Bool {
        guard let value = extra[tweak.key] else { return false }
        return valueMatches(value, tweak.value)
    }

    /// Compare plist values numerically/recursively, the way MobileGestalt
    /// stores capability flags and arrays.
    static func valueMatches(_ a: Any, _ b: Any) -> Bool {
        if let na = a as? NSNumber, let nb = b as? NSNumber {
            return na.compare(nb) == .orderedSame
        }
        if let aa = a as? [Any], let ba = b as? [Any] {
            guard aa.count == ba.count else { return false }
            return zip(aa, ba).allSatisfy { valueMatches($0.0, $0.1) }
        }
        if let da = a as? [String: Any], let db = b as? [String: Any] {
            guard da.count == db.count else { return false }
            return da.allSatisfy { key, value in
                db[key].map { valueMatches(value, $0) } ?? false
            }
        }
        return (a as AnyObject).isEqual(b)
    }

    /// Every key this tool manages, so Apply can remove the ones left off.
    static let managedKeys: Set<String> = {
        var s = Set<String>()
        for g in MGGroup.allCases {
            for t in tweaks(in: g) { s.insert(t.key); s.formUnion(t.companions) }
        }
        s.insert(regionCode); s.insert(regionSysconfig); s.insert(prodType); s.insert(modelNumber)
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

    private static func coreNumber(_ b: String) -> Int {
        guard let li = b.firstIndex(where: { $0.isLetter }) else { return 0 }
        let after = b[b.index(after: li)...]
        return Int(after.prefix(while: { $0.isNumber })) ?? 0
    }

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
            if train(b) == "24C" { return coreNumber(b) <= 5037 }
            return false
        }
        return true
    }

    /// True on iOS 26.x specifically. The MobileGestalt override there doesn't
    /// survive a reboot reliably, so the tool is shown but disabled on 26.
    static var isiOS26: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 26
    }
}
