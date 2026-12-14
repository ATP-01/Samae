// SPDX-License-Identifier: GPL-3.0-only
//
//  SpringBoard.swift
//  Catalog of SpringBoard / global-domain preference switches and the model
//  that reads, toggles and applies them.
//
//  Key names and target domains are taken from leminlimez/Nugget's tweak_loader
//  (GPL-3.0). Nugget delivers them through the Managed Preferences domain via a
//  backup restore; Facet writes the matching user-domain preference file through
//  hotd0g instead. These are private keys: a project using one does not mean it
//  is honored on every iOS version or device.
//

import Foundation
import SwiftUI

/// One boolean preference switch. "On" means the key is present and true; "off"
/// means the key is removed.
struct SBTweak: Identifiable {
    let key: String
    let domain: PlistDomain
    let group: String
    let titleKey: String
    let detailKey: String
    /// Bound with BSDefaultDomainOptionInternalOnly (0x4) in iOS 27 SpringBoardFoundation;
    /// ignored on customer builds unless internal UI is enabled.
    var internalOnly: Bool = false
    /// Optional non-boolean value to write when toggled on (nil writes `true`).
    var onValue: Any? = nil
    /// Minimum major iOS version this tweak applies to; hidden on older systems.
    var minOSMajor: Int? = nil
    /// Companion boolean keys in the same domain toggled alongside `key`.
    var companionKeys: [String] = []
    /// When set, this is a numeric value driven by a slider instead of a plain
    /// boolean. The value written on "on" is `sliderMinutes * spec.secondsMultiplier`.
    var slider: SBSliderSpec? = nil

    var id: String { key }
}

/// Describes a numeric slider for an `SBTweak`. The slider is shown in the
/// tweak's own units (e.g. minutes); the value written to disk is the slider
/// value multiplied by `secondsMultiplier`.
struct SBSliderSpec {
    let minValue: Double
    let maxValue: Double
    let defaultValue: Double
    let step: Double
    /// Short unit label key shown next to the value (e.g. "min").
    let unitKey: String
    /// Written value = slider value × this. Use 60 to store minutes as seconds.
    let secondsMultiplier: Double
}

enum SBCatalog {
    static let groups: [String] = [
        "Dynamic Island", "Lock Screen", "Power", "Date & Time", "Status Bar",
        "AirDrop", "Writing Direction", "Liquid Glass", "Animations", "Experimental", "Camera",
        "Display", "Safari", "Clipboard", "Accessibility", "Developer",
    ]

    static let tweaks: [SBTweak] = [
        // Dynamic Island
        SBTweak(key: "SBAlwaysShowSystemApertureInSnapshots", domain: .globalPreferences, group: "Dynamic Island",
                titleKey: "Show Dynamic Island in screenshots",
                detailKey: "On a device with a Dynamic Island, screenshots keep showing it even with no Live Activity.",
                internalOnly: true),
        SBTweak(key: "SBSuppressDynamicIslandCompletely", domain: .globalPreferences, group: "Dynamic Island",
                titleKey: "Hide the Dynamic Island UI",
                detailKey: "Suppresses the software Dynamic Island while using the device. The physical cutout stays.",
                internalOnly: true),
        // Lock Screen
        SBTweak(key: "SBShowAuthenticationEngineeringUI", domain: .globalPreferences, group: "Lock Screen",
                titleKey: "Show authentication debug lines",
                detailKey: "Draws the red/green engineering indicators during Lock Screen authentication.",
                internalOnly: true),
        SBTweak(key: "SBNeverBreadcrumb", domain: .globalPreferences, group: "Lock Screen",
                titleKey: "Hide the back-to-app breadcrumb",
                detailKey: "Removes the top-left “back to …” chip after following a link into another app."),
        SBTweak(key: "SBShowSupervisionTextOnLockScreen", domain: .globalPreferences, group: "Lock Screen",
                titleKey: "Show supervision text on Lock Screen",
                detailKey: "Shows the device-supervision line on the Lock Screen."),
        SBTweak(key: "SBDontLockAfterCrash", domain: .globalPreferences, group: "Lock Screen",
                titleKey: "Don’t lock after a crash",
                detailKey: "Keeps the device unlocked after a SpringBoard crash instead of returning to the Lock Screen."),
        SBTweak(key: "SBMinimumLockscreenIdleTime", domain: .globalPreferences, group: "Lock Screen",
                titleKey: "Minimum Lock Screen idle time",
                detailKey: "Minimum time the Lock Screen stays idle before it dims/locks. Stored in seconds; set it in minutes below.",
                slider: SBSliderSpec(minValue: 1, maxValue: 5, defaultValue: 5, step: 1, unitKey: "min", secondsMultiplier: 60)),
        // Power
        SBTweak(key: "SBHideACPower", domain: .globalPreferences, group: "Power",
                titleKey: "Hide the charging banner",
                detailKey: "Hides the on-screen charging notice. Charging itself is unchanged."),
        SBTweak(key: "SBDontDimOrLockOnAC", domain: .globalPreferences, group: "Power",
                titleKey: "Stay awake while charging",
                detailKey: "Keeps the screen from auto-dimming and locking while connected to power."),
        SBTweak(key: "SBHideLowPowerAlerts", domain: .globalPreferences, group: "Power",
                titleKey: "Hide low power alerts",
                detailKey: "Hides the low-battery prompts. It does not turn on Low Power Mode."),
        // Date & Time
        SBTweak(key: "AppleICUTimeFormatStrings", domain: .globalPreferences, group: "Date & Time",
                titleKey: "Show seconds in system time (HH:mm:ss)",
                detailKey: "Sets AppleICUTimeFormatStrings so system time displays seconds. Force-restart after applying.",
                onValue: ["1": "HH:mm:ss", "2": "HH:mm:ss"]),
        // Status Bar
        SBTweak(key: "UIStatusBarShowBuildVersion", domain: .globalPreferences, group: "Status Bar",
                titleKey: "Show build number in the status bar",
                detailKey: "Replaces the status-bar clock area with the system build number."),
        SBTweak(key: "SBDisableClockIconSecondsHand", domain: .globalPreferences, group: "Status Bar",
                titleKey: "Freeze the Clock icon second hand",
                detailKey: "Stops the live second hand on the Clock app icon."),
        // Camera (verified customer-build preferences in com.apple.camera.plist)
        SBTweak(key: "CAMUserPreferenceEnableHistogram", domain: .camera, group: "Camera",
                titleKey: "Live histogram",
                detailKey: "Shows a real-time luminance/color histogram in the Camera viewfinder.",
                companionKeys: ["CAMFeatureDevelopmentEnableHistogram"]),
        SBTweak(key: "CAMUserPreferenceEnableZoomPIP", domain: .camera, group: "Camera",
                titleKey: "Telephoto zoom PIP",
                detailKey: "Shows a corner framing preview window when zoomed in."),
        SBTweak(key: "CAMUserPreferenceEnableCaptureIndicators", domain: .camera, group: "Camera",
                titleKey: "Viewfinder pro indicators",
                detailKey: "Enables top-bar capture indicators in the Camera viewfinder.",
                companionKeys: ["CAMFeatureDevelopmentCaptureIndicatorsSupported"]),
        SBTweak(key: "CAMUserPreferenceAlwaysShowExposureDurationIndicator", domain: .camera, group: "Camera",
                titleKey: "Always show shutter speed",
                detailKey: "Keeps the live exposure duration visible in the viewfinder."),
        SBTweak(key: "CAMUserPreferenceAlwaysShowWhiteBalanceIndicator", domain: .camera, group: "Camera",
                titleKey: "Always show white balance",
                detailKey: "Keeps the live white balance visible in the viewfinder."),
        SBTweak(key: "CAMUserPreferenceEnableFrontRearSimultaneousVideo", domain: .camera, group: "Camera",
                titleKey: "Dual front & rear video",
                detailKey: "Enables simultaneous front and rear video recording in Camera."),
        // Display (QuartzCore / CoreAnimation)
        SBTweak(key: "CAEnableExternalHighRefreshRateAndVRR", domain: .coreAnimation, group: "Display",
                titleKey: "External display high refresh rate & VRR",
                detailKey: "Unlocks high refresh rate and Variable Refresh Rate (VRR) on external USB-C displays."),
        // Safari
        SBTweak(key: "DebugUnlimitedTabsEnabled", domain: .safari, group: "Safari",
                titleKey: "Unlimited Safari tabs",
                detailKey: "Removes Safari’s 500-tab limit."),
        SBTweak(key: "WBSAutoDarkModeEnabled", domain: .safari, group: "Safari",
                titleKey: "Safari automatic dark mode for web pages",
                detailKey: "Enables Safari’s built-in automatic dark appearance for light websites (iOS 27+).",
                minOSMajor: 27),
        // Clipboard
        SBTweak(key: "UseContinuity", domain: .pasteboard, group: "Clipboard",
                titleKey: "Disable Universal Clipboard only",
                detailKey: "Stops cross-device clipboard sync while keeping Handoff enabled.",
                onValue: false),
        SBTweak(key: "AnnounceAllPastes", domain: .pasteboard, group: "Clipboard",
                titleKey: "Announce all silent pastes",
                detailKey: "Forces the top paste banner even for silently allowed background reads."),
        SBTweak(key: "PlaySoundOnPaste", domain: .pasteboard, group: "Clipboard",
                titleKey: "Play sound on paste",
                detailKey: "Plays a system alert sound whenever an app reads or pastes from the clipboard."),
        // Accessibility & Haptics
        SBTweak(key: "AXSBackTapConfirmationBannerEnabled", domain: .accessibility, group: "Accessibility",
                titleKey: "Hide Back Tap confirmation banner",
                detailKey: "Suppresses the top notification banner when triggering Back Tap.",
                onValue: false),
        SBTweak(key: "AXSHapticMusicEnhancedPercussion", domain: .accessibility, group: "Accessibility",
                titleKey: "Music Haptics enhanced percussion",
                detailKey: "Boosts drum and percussion tactile feedback in Music Haptics."),
        SBTweak(key: "AXSHapticMusicEnhancedVocals", domain: .accessibility, group: "Accessibility",
                titleKey: "Music Haptics enhanced vocals",
                detailKey: "Boosts vocal tactile feedback in Music Haptics."),
        SBTweak(key: "AXSAssistiveTouchBubbleModeEnabled", domain: .accessibility, group: "Accessibility",
                titleKey: "AssistiveTouch bubble mode",
                detailKey: "Enables the floating bubble interaction style for AssistiveTouch."),
        // AirDrop
        SBTweak(key: "OverrideTimeLimitEveryoneMode", domain: .sharingd, group: "AirDrop",
                titleKey: "Keep AirDrop on Everyone",
                detailKey: "Overrides the 10-minute limit so AirDrop stays on “Everyone” instead of reverting to Contacts Only."),
        // Writing Direction
        SBTweak(key: "NSForceRightToLeftWritingDirection", domain: .globalPreferences, group: "Writing Direction",
                titleKey: "Force right-to-left layout",
                detailKey: "Forces the whole system UI into right-to-left writing direction, regardless of language. Force-restart after applying."),
        SBTweak(key: "NSForceLeftToRightWritingDirection", domain: .globalPreferences, group: "Writing Direction",
                titleKey: "Force left-to-right layout",
                detailKey: "Forces the whole system UI into left-to-right writing direction, regardless of language. Force-restart after applying."),
        // Liquid Glass
        SBTweak(key: "SBDisableGlassDock", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disable the glass dock",
                detailKey: "Turns off the Liquid Glass dock background and uses the legacy opaque dock."),
        SBTweak(key: "SBDisableSpecularEverywhereUsingLSSAssertion", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disable glass specular highlights",
                detailKey: "Removes the Liquid Glass specular/shine highlights across system surfaces."),
        SBTweak(key: "SBDisallowGlassTime", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disallow glass Lock Screen clock",
                detailKey: "Stops the Lock Screen time from using the Liquid Glass treatment."),
        SBTweak(key: "SBIconVisibility", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Icon visibility override",
                detailKey: "Toggles the SBIconVisibility override. Test the effect on your build."),
        SBTweak(key: "SBDisallowGlassButtons", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disallow glass buttons",
                detailKey: "Stops SpringBoard buttons from using the Liquid Glass material."),
        SBTweak(key: "SBDisallowGlassLockScreen", domain: .globalPreferences, group: "Liquid Glass",
                titleKey: "Disallow glass on the Lock Screen",
                detailKey: "Turns off the Liquid Glass treatment across the Lock Screen."),
        // Animations
        SBTweak(key: "SBDisableIconFlyInAnimation", domain: .globalPreferences, group: "Animations",
                titleKey: "Disable icon fly-in animation",
                detailKey: "Skips the animation of Home Screen icons flying in after unlocking or closing an app."),
        // Experimental (iOS 27.3 keys \u2014 available to every user to try)
        SBTweak(key: "SBForceAllAppsToSupportLimitedResizing", domain: .globalPreferences, group: "Experimental",
                titleKey: "Force all apps to support limited resizing",
                detailKey: "Lets every app be resized into the new limited window sizes, even apps that do not opt in."),
        SBTweak(key: "SBForceButterfly", domain: .globalPreferences, group: "Experimental",
                titleKey: "Force Butterfly",
                detailKey: "Forces the internal \u201cButterfly\u201d layout mode on."),
        SBTweak(key: "SBHomeScreenShowsSearchButton", domain: .globalPreferences, group: "Experimental",
                titleKey: "Show Home Screen search button",
                detailKey: "Shows the Search button above the dock on the Home Screen."),
        SBTweak(key: "SBHorizontalReachabilityEnabledIfSupported", domain: .globalPreferences, group: "Experimental",
                titleKey: "Horizontal Reachability",
                detailKey: "Enables horizontal Reachability on devices that support it."),
        SBTweak(key: "SBRequireFreshTouch", domain: .globalPreferences, group: "Experimental",
                titleKey: "Require fresh touch",
                detailKey: "Requires a new, fresh touch before certain gestures are recognized."),
        SBTweak(key: "SBShouldSupportVerticalBars", domain: .globalPreferences, group: "Experimental",
                titleKey: "Support vertical bars",
                detailKey: "Enables the vertical status-bar layout where supported."),
        SBTweak(key: "SBShowHingeAngleHUD", domain: .globalPreferences, group: "Experimental",
                titleKey: "Show hinge angle HUD",
                detailKey: "Shows a developer overlay with the device hinge angle (foldable hardware)."),
        SBTweak(key: "SBStatusBarSingleTapOpensControlCenter", domain: .globalPreferences, group: "Experimental",
                titleKey: "Single-tap status bar opens Control Center",
                detailKey: "Opens Control Center with a single tap on the status bar instead of a swipe."),
        // Developer
        SBTweak(key: "MetalForceHudEnabled", domain: .globalPreferences, group: "Developer",
                titleKey: "Metal performance HUD",
                detailKey: "Forces the Metal performance overlay on apps that render with Metal."),
        SBTweak(key: "AccessoryDeveloperEnabled", domain: .globalPreferences, group: "Developer",
                titleKey: "Accessory developer mode",
                detailKey: "Enables the accessory developer options."),
    ]

    /// On iOS 27+, `/private/var/mobile/Library/Preferences/com.apple.springboard.plist`
    /// is unwritable from a sandboxed app and SpringBoard does not pick up its keys
    /// from `.GlobalPreferences.plist`. Show only `.GlobalPreferences` tweaks on iOS 27+.
    static var springboardDomainWritable: Bool {
        !ProcessInfo.processInfo.isOperatingSystemAtLeast(
            OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0))
    }

    /// Every catalog tweak is shown so the SpringBoard-domain switches can be
    /// tested on iOS 27 too; `springboardDomainWritable` still reports whether
    /// those writes are expected to stick.
    static var availableTweaks: [SBTweak] {
        let major = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        return tweaks.filter { ($0.minOSMajor ?? 0) <= major }
    }

    static var availableGroups: [String] {
        let active = Set(availableTweaks.map(\.group))
        return groups.filter { active.contains($0) }
    }

    static func availableTweaks(for domains: Set<PlistDomain>) -> [SBTweak] {
        availableTweaks.filter { domains.contains($0.domain) }
    }

    static func availableGroups(for domains: Set<PlistDomain>) -> [String] {
        let active = Set(availableTweaks(for: domains).map(\.group))
        return groups.filter { active.contains($0) }
    }

    static func tweaks(in group: String, domains: Set<PlistDomain>) -> [SBTweak] {
        availableTweaks(for: domains).filter { $0.group == group }
    }

    static func tweaks(in group: String) -> [SBTweak] {
        availableTweaks.filter { $0.group == group }
    }

    static func tweaks(for domain: PlistDomain) -> [SBTweak] {
        availableTweaks.filter { $0.domain == domain }
    }
}

@MainActor
final class SpringBoardModel: ObservableObject {
    /// Desired on/off state per key, seeded from disk.
    @Published var state: [String: Bool] = [:]
    /// Desired slider value (in the tweak's own units) per slider-tweak key.
    @Published var sliderValues: [String: Double] = [:]
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var log: [String] = []
    @Published var alertMessage: String?
    @Published var loaded = false
    @Published var diagnostics = ""
    /// Set when an apply succeeded, so the view can offer a NeoSpring respring.
    @Published var suggestRespring = false

    private var baseline: [String: Bool] = [:]
    private var baselineSliders: [String: Double] = [:]

    var accessMethod: String { PlistStore.shared.accessMethod }
    var hasBackup: Bool { PlistDomain.allCases.contains { PlistStore.shared.hasBackup($0) } }

    func hasBackup(for domains: Set<PlistDomain>) -> Bool {
        domains.contains { PlistStore.shared.hasBackup($0) }
    }

    var dirty: Bool { state != baseline }

    func isDirty(for domains: Set<PlistDomain>) -> Bool {
        SBCatalog.availableTweaks(for: domains).contains { tweak in
            if state[tweak.key] != baseline[tweak.key] { return true }
            if tweak.slider != nil, state[tweak.key] == true,
               sliderValues[tweak.key] != baselineSliders[tweak.key] { return true }
            return false
        }
    }

    func load() async {
        guard !loaded else { return }
        let store = PlistStore.shared
        let activeDomains = Array(Set(SBCatalog.availableTweaks.map(\.domain)))
        let (snapshot, sliders): ([String: Bool], [String: Double]) = await Task.detached {
            var result: [String: Bool] = [:]
            var sliderResult: [String: Double] = [:]
            for domain in activeDomains {
                let dict = store.dictionary(for: domain)
                for tweak in SBCatalog.tweaks(for: domain) {
                    if let spec = tweak.slider {
                        result[tweak.key] = dict[tweak.key] != nil
                        if let raw = dict[tweak.key] as? NSNumber {
                            sliderResult[tweak.key] = (raw.doubleValue / spec.secondsMultiplier)
                                .clamped(spec.minValue, spec.maxValue)
                        } else {
                            sliderResult[tweak.key] = spec.defaultValue
                        }
                    } else if tweak.onValue != nil {
                        result[tweak.key] = dict[tweak.key] != nil
                    } else {
                        result[tweak.key] = (dict[tweak.key] as? Bool) ?? false
                    }
                }
            }
            return (result, sliderResult)
        }.value
        state = snapshot
        baseline = snapshot
        sliderValues = sliders
        baselineSliders = sliders
        loaded = true
        SamaeLog.shared.append("[springboard] loaded \(snapshot.count) toggles from system plists")
    }

    func apply(domains: Set<PlistDomain> = Set(PlistDomain.allCases)) async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Applying changes…")
        log = []
        let collector = LineCollector(tag: "springboard")
        let desired = state
        let base = baseline
        let desiredSliders = sliderValues
        let baseSliders = baselineSliders
        let store = PlistStore.shared
        let targetDomains = PlistDomain.allCases.filter { domains.contains($0) }

        let result: Result<Bool, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var usedFallback = false
                for domain in targetDomains {
                    var changes: [String: Any?] = [:]
                    for tweak in SBCatalog.tweaks(for: domain) {
                        let toggleChanged = desired[tweak.key] != base[tweak.key]
                        let sliderChanged = tweak.slider != nil && desired[tweak.key] == true
                            && desiredSliders[tweak.key] != baseSliders[tweak.key]
                        guard toggleChanged || sliderChanged else { continue }
                        // updateValue keeps an explicit nil in the dictionary; a
                        // plain subscript assignment of nil would drop the key.
                        if desired[tweak.key] == true {
                            if let spec = tweak.slider {
                                let minutes = (desiredSliders[tweak.key] ?? spec.defaultValue)
                                    .clamped(spec.minValue, spec.maxValue)
                                changes.updateValue(Int((minutes * spec.secondsMultiplier).rounded()), forKey: tweak.key)
                            } else {
                                changes.updateValue(tweak.onValue ?? true, forKey: tweak.key)
                            }
                            for extra in tweak.companionKeys {
                                changes.updateValue(true, forKey: extra)
                            }
                        } else {
                            changes.updateValue(Optional<Any>.none, forKey: tweak.key)
                            for extra in tweak.companionKeys {
                                changes.updateValue(Optional<Any>.none, forKey: extra)
                            }
                        }
                    }
                    if !changes.isEmpty {
                        if try store.write(domain, changes: changes, log: { collector.add($0) }) {
                            usedFallback = true
                        }
                    }
                }
                return .success(usedFallback)
            } catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value

        busy = false
        log = collector.snapshot
        switch result {
        case .success(let requiresReboot):
            for tweak in SBCatalog.availableTweaks(for: domains) {
                baseline[tweak.key] = desired[tweak.key]
                if tweak.slider != nil { baselineSliders[tweak.key] = desiredSliders[tweak.key] }
            }
            suggestRespring = !requiresReboot
            if requiresReboot {
                alertMessage = L("Changes written directly to disk. Reboot your device immediately without respringing — cfprefsd ignores disk writes on respring and may overwrite them.")
            } else {
                alertMessage = L("Changes written. Refresh SpringBoard to apply them.")
            }
        case .failure(let error):
            suggestRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func restoreOriginal(domains: Set<PlistDomain> = Set(PlistDomain.allCases)) async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Restoring…")
        log = []
        let collector = LineCollector(tag: "springboard")
        let store = PlistStore.shared
        let targetDomains = PlistDomain.allCases.filter { domains.contains($0) && store.hasBackup($0) }
        let result: Result<Bool, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var usedFallback = false
                for domain in targetDomains {
                    if try store.restore(domain, log: { collector.add($0) }) {
                        usedFallback = true
                    }
                }
                return .success(usedFallback)
            } catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success(let requiresReboot):
            loaded = false
            await load()
            suggestRespring = !requiresReboot
            if requiresReboot {
                alertMessage = L("Original preferences restored on disk. Reboot your device immediately without respringing so cfprefsd loads the restored file.")
            } else {
                alertMessage = L("Original preferences restored. Refresh SpringBoard to apply.")
            }
        case .failure(let error):
            suggestRespring = false
            alertMessage = L("Failed: ") + error.localizedDescription
        }
    }

    func runDiagnostics() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Running diagnostics…")
        let text = await Task.detached { PlistStore.shared.diagnostics() }.value
        diagnostics = text
        busy = false
    }
}

private extension Double {
    func clamped(_ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, self)) }
}
