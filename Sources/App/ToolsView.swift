// SPDX-License-Identifier: GPL-3.0-only
//
//  ToolsView.swift
//  The Tools home: one row per tool.
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ToolsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var updates: UpdateModel
    @AppStorage(AppThemeStore.key) private var themeID = "default"

    var body: some View {
        List {
            if let update = updates.available {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.title2).foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(String(format: L("Update available: %@"), update.version))
                                    .font(.headline)
                                Text(String(format: L("You have %@. Tap to view the release."), Brand.version))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        HStack {
                            Link(destination: update.url) {
                                Label(L("Get update"), systemImage: "arrow.up.right.square")
                            }
                            .buttonStyle(.borderedProminent)
                            Spacer()
                            Button(L("Dismiss")) { updates.dismiss() }
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .themedCard()
            }

            Section(L("Wallet")) {
                NavigationLink {
                    WalletCardTool()
                } label: {
                    ToolRow(icon: "creditcard", tint: .green,
                            title: L("Wallet Card Face"),
                            detail: L("Replace pass artwork"))
                }
                .themedCard()
            }

            Section(L("System")) {
                NavigationLink {
                    LockScreenTool(refreshSpringBoard: { model.respring() })
                } label: {
                    ToolRow(icon: "circle.grid.3x3.fill", tint: .purple,
                            title: "Passcode Theme",
                            detail: "Customize system passcode key artwork")
                }
                .themedCard()
                NavigationLink {
                    DialerThemeTool()
                } label: {
                    ToolRow(icon: "circle.grid.cross.fill", tint: .green,
                            title: L("Dialer Theme"),
                            detail: L("Replace the Phone dialpad key artwork"))
                }
                .themedCard()
                NavigationLink {
                    ResolutionTool()
                } label: {
                    ToolRow(icon: "rectangle.ratio.3.to.4", tint: .indigo,
                            title: L("Change Resolution"),
                            detail: L("Set a custom render resolution"))
                }
                .themedCard()
                NavigationLink {
                    PosterTool()
                } label: {
                    ToolRow(icon: "photo.on.rectangle.angled", tint: .cyan,
                            title: L("Wallpapers"),
                            detail: L("Apply PosterBoard .tendies packs"))
                }
                .themedCard()
                NavigationLink {
                    IconThemeTool()
                } label: {
                    ToolRow(icon: "app.badge.checkmark", tint: .pink,
                            title: L("Icon Themes"),
                            detail: L("Theme your app icons & auto-hide originals"))
                }
                .themedCard()
                NavigationLink {
                    BadgeTool()
                } label: {
                    ToolRow(icon: "app.badge", tint: .red,
                            title: L("App Badges"),
                            detail: L("Customize or clear Home Screen red badges"))
                }
                .themedCard()
                NavigationLink {
                    StatusBarTool()
                } label: {
                    ToolRow(icon: "cellularbars", tint: .blue,
                            title: L("Status Bar"),
                            detail: L("Carrier, battery and bars (dual-SIM)"))
                }
                .themedCard()
                NavigationLink {
                    SpringBoardTool(domains: [.camera], titleKey: "Camera")
                } label: {
                    ToolRow(icon: "camera.aperture", tint: .teal,
                            title: L("Camera"),
                            detail: L("Hidden camera switches"))
                }
                .themedCard()
                NavigationLink {
                    SpringBoardTool(domains: [.springboard, .globalPreferences, .sharingd, .coreAnimation, .safari, .pasteboard, .accessibility, .coreMotion, .appStore, .backboardd, .wifiUI, .tapToRadar, .wifiApp, .chronod], titleKey: "System Tweaks", hiddenGroups: SBProfileCatalog.experimentalGroups.union(["Liquid Glass"]))
                } label: {
                    ToolRow(icon: "switch.2", tint: .indigo,
                            title: L("System Tweaks"),
                            detail: L("Hidden preference toggles"))
                }
                .themedCard()
                NavigationLink {
                    SpringBoardTool(domains: [.globalPreferences, .mobileBluetoothDebug, .coreCaptureBT, .apsd, .persistentConnection, .assistantLogging, .voiceTrigger, .voiceServicesLogging, .commcenter, .ccPerformanceTrace, .coreAudioCAReporting, .tailspin, .powerlogd, .locationd, .gpsd, .homed], titleKey: "Experimental", onlyGroups: SBProfileCatalog.experimentalGroups)
                } label: {
                    ToolRow(icon: "flask", tint: .orange,
                            title: L("Experimental"),
                            detail: L("Diagnostic profile keys & experimental toggles"))
                }
                .themedCard()
                NavigationLink {
                    UIKitTool()
                } label: {
                    ToolRow(icon: "square.on.square.dashed", tint: .blue,
                            title: L("UIKit"),
                            detail: L("Private UIKit keys, per-app or global"))
                }
                .themedCard()
                NavigationLink {
                    SpringBoardTool(domains: [.softwareUpdateServices], titleKey: "Software Updates", onlyGroups: Set(SUCatalog.groups))
                } label: {
                    ToolRow(icon: "arrow.triangle.2.circlepath.circle", tint: .green,
                            title: L("Software Updates"),
                            detail: L("softwareupdateservicesd preference keys"))
                }
                .themedCard()
                NavigationLink {
                    LiquidGlassTool()
                } label: {
                    ToolRow(icon: "circle.hexagongrid.fill", tint: .pink,
                            title: L("Liquid Glass"),
                            detail: L("Glass switches for the system and X"))
                }
                .themedCard()
                NavigationLink {
                    OTATool()
                } label: {
                    ToolRow(icon: "arrow.down.circle.dotted", tint: .orange,
                            title: L("OTA Update"),
                            detail: L("Block or restore iOS software updates"))
                }
                .themedCard()
                NavigationLink {
                    LaunchImagesView()
                } label: {
                    ToolRow(icon: "photo.on.rectangle", tint: .pink,
                            title: L("App Launch Images"),
                            detail: L("Replace per-app launch artwork"))
                }
                .themedCard()
                NavigationLink {
                    AppSoundsView()
                } label: {
                    ToolRow(icon: "speaker.wave.2", tint: .teal,
                            title: L("App Sound Files"),
                            detail: L("Replace per-app bundled sounds"))
                }
                .themedCard()
                if MGCompat.isSupported {
                    NavigationLink {
                        MobileGestaltTool()
                    } label: {
                        ToolRow(icon: "cpu", tint: .mint,
                                title: L("MobileGestalt"),
                                detail: L("Device capability flags (iOS 26 – 27.3 b1)"))
                    }
                    .themedCard()
                }
                NavigationLink {
                    SystemActionsView()
                } label: {
                    ToolRow(icon: "wrench.and.screwdriver.fill", tint: .brown,
                            title: L("System Actions"),
                            detail: L("Screen Time & watchOS compatibility"))
                }
                .themedCard()
                NavigationLink {
                    CleanerView()
                } label: {
                    ToolRow(icon: "sparkles", tint: .mint,
                            title: L("Cleaner"),
                            detail: L("Free app caches and logs"))
                }
                .themedCard()
                NavigationLink {
                    CarPlayWallpaperTool()
                } label: {
                    ToolRow(icon: "car.fill", tint: .blue,
                            title: L("CarPlay Wallpaper"),
                            detail: L("Replace the CarPlay wallpapers"))
                }
                .themedCard()
                NavigationLink {
                    CallToneTool()
                } label: {
                    ToolRow(icon: "phone.badge.waveform", tint: .orange,
                            title: L("Call Recording Tones"),
                            detail: L("Silence the disclosure beeps"))
                }
                .themedCard()
                NavigationLink {
                    ProfilesTool()
                } label: {
                    ToolRow(icon: "checklist", tint: .gray,
                            title: L("Configuration Profiles"),
                            detail: L("Edit restriction & supervision switches"))
                }
                .themedCard()
            }

            Section {
                Button {
                    model.respring()
                } label: {
                    ToolRow(icon: "arrow.triangle.2.circlepath", tint: .purple,
                            title: L("Refresh SpringBoard"),
                            detail: L("Reload the home screen to apply system changes"))
                }
                .themedCard()
                NavigationLink {
                    SettingsTransfer()
                } label: {
                    ToolRow(icon: "arrow.left.arrow.right", tint: .teal,
                            title: L("Transfer settings"),
                            detail: L("Import or export settings and presets"))
                }
                .themedCard()
                NavigationLink {
                    LogView()
                } label: {
                    ToolRow(icon: "text.alignleft", tint: .gray,
                            title: L("Session Log"),
                            detail: L("What each operation did"))
                }
                .themedCard()
            }
        }
        .navigationTitle(Brand.name)
        .themedScreenBackground(themeID)
    }
}

struct ToolRow: View {
    let icon: String
    let tint: Color
    let title: String
    let detail: String
    @AppStorage(IconStyleSetting.key) private var useGlassIcons = true

    var body: some View {
        HStack(spacing: 12) {
            iconBadge
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var iconBadge: some View {
        if useGlassIcons {
            // Liquid Glass badge: a translucent glass surface tinted by the tool.
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .samaeGlassSurface(cornerRadius: 8, tint: tint.opacity(0.35))
        } else {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}
