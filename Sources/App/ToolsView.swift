// SPDX-License-Identifier: GPL-3.0-only
//
//  ToolsView.swift
//  The Tools home: one row per tool, with a search field.
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ToolsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var updates: UpdateModel
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @State private var toolQuery = ""

    /// A single navigable tool row, held as data so the list can be searched.
    private struct ToolDef: Identifiable {
        let id = UUID()
        let icon: String
        let tint: Color
        let title: String
        let detail: String
        let destination: AnyView
        var enabled: Bool = true
    }

    // MARK: Catalog

    private var walletTools: [ToolDef] {
        [
            ToolDef(icon: "creditcard", tint: .green,
                    title: L("Wallet Card Face"), detail: L("Replace pass artwork"),
                    destination: AnyView(WalletCardTool())),
        ]
    }

    private var systemTools: [ToolDef] {
        var items: [ToolDef] = [
            ToolDef(icon: "circle.grid.3x3.fill", tint: .purple,
                    title: "Passcode Theme", detail: "Customize system passcode key artwork",
                    destination: AnyView(LockScreenTool(refreshSpringBoard: { model.respring() }))),
            ToolDef(icon: "circle.grid.cross.fill", tint: .green,
                    title: L("Dialer Theme"), detail: L("Replace the Phone dialpad key artwork"),
                    destination: AnyView(DialerThemeTool())),
            ToolDef(icon: "rectangle.ratio.3.to.4", tint: .indigo,
                    title: L("Change Resolution"), detail: L("Set a custom render resolution"),
                    destination: AnyView(ResolutionTool())),
            ToolDef(icon: "photo.on.rectangle.angled", tint: .cyan,
                    title: L("Wallpapers"), detail: L("Apply PosterBoard .tendies packs"),
                    destination: AnyView(PosterTool())),
            ToolDef(icon: "app.badge.checkmark", tint: .pink,
                    title: L("Icon Themes"), detail: L("Theme your app icons & auto-hide originals"),
                    destination: AnyView(IconThemeTool())),
            ToolDef(icon: "app.badge", tint: .red,
                    title: L("App Badges"), detail: L("Customize or clear Home Screen red badges"),
                    destination: AnyView(BadgeTool())),
            ToolDef(icon: "cellularbars", tint: .blue,
                    title: L("Status Bar"), detail: L("Carrier, battery and bars (dual-SIM)"),
                    destination: AnyView(StatusBarTool())),
            ToolDef(icon: "camera.aperture", tint: .teal,
                    title: L("Camera"), detail: L("Hidden camera switches"),
                    destination: AnyView(SpringBoardTool(domains: [.camera], titleKey: "Camera"))),
            ToolDef(icon: "switch.2", tint: .indigo,
                    title: L("System Tweaks"), detail: L("Hidden preference toggles"),
                    destination: AnyView(SpringBoardTool(domains: [.springboard, .globalPreferences, .sharingd, .coreAnimation, .safari, .pasteboard, .accessibility, .coreMotion, .appStore, .backboardd, .wifiUI, .tapToRadar, .wifiApp, .chronod], titleKey: "System Tweaks", hiddenGroups: SBProfileCatalog.experimentalGroups.union(["Liquid Glass"])))),
            ToolDef(icon: "flask", tint: .orange,
                    title: L("Experimental"), detail: L("Diagnostic profile keys & experimental toggles"),
                    destination: AnyView(SpringBoardTool(domains: [.globalPreferences, .mobileBluetoothDebug, .coreCaptureBT, .apsd, .persistentConnection, .assistantLogging, .voiceTrigger, .voiceServicesLogging, .commcenter, .ccPerformanceTrace, .coreAudioCAReporting, .tailspin, .powerlogd, .locationd, .gpsd, .homed], titleKey: "Experimental", onlyGroups: SBProfileCatalog.experimentalGroups))),
            ToolDef(icon: "square.on.square.dashed", tint: .blue,
                    title: L("UIKit"), detail: L("Private UIKit keys, per-app or global"),
                    destination: AnyView(UIKitTool())),
            ToolDef(icon: "arrow.triangle.2.circlepath.circle", tint: .green,
                    title: L("Software Updates"), detail: L("softwareupdateservicesd preference keys"),
                    destination: AnyView(SpringBoardTool(domains: [.softwareUpdateServices], titleKey: "Software Updates", onlyGroups: Set(SUCatalog.groups)))),
            ToolDef(icon: "circle.hexagongrid.fill", tint: .pink,
                    title: L("Liquid Glass"), detail: L("Glass switches for the system and X"),
                    destination: AnyView(LiquidGlassTool())),
            ToolDef(icon: "arrow.down.circle.dotted", tint: .orange,
                    title: L("OTA Update"), detail: L("Block or restore iOS software updates"),
                    destination: AnyView(OTATool())),
            ToolDef(icon: "photo.on.rectangle", tint: .pink,
                    title: L("App Launch Images"), detail: L("Replace per-app launch artwork"),
                    destination: AnyView(LaunchImagesView())),
            ToolDef(icon: "speaker.wave.2", tint: .teal,
                    title: L("App Sound Files"), detail: L("Replace per-app bundled sounds"),
                    destination: AnyView(AppSoundsView())),
        ]
        if MGCompat.isSupported {
            items.append(ToolDef(icon: "cpu", tint: .mint,
                    title: L("MobileGestalt"), detail: L("Device capability flags (iOS 26 – 27.3 b1)"),
                    destination: AnyView(MobileGestaltTool()),
                    enabled: !MGCompat.isiOS26))
        }
        items.append(contentsOf: [
            ToolDef(icon: "wrench.and.screwdriver.fill", tint: .brown,
                    title: L("System Actions"), detail: L("Screen Time & watchOS compatibility"),
                    destination: AnyView(SystemActionsView())),
            ToolDef(icon: "sparkles", tint: .mint,
                    title: L("Cleaner"), detail: L("Free app caches and logs"),
                    destination: AnyView(CleanerView())),
            ToolDef(icon: "car.fill", tint: .blue,
                    title: L("CarPlay Wallpaper"), detail: L("Replace the CarPlay wallpapers"),
                    destination: AnyView(CarPlayWallpaperTool())),
            ToolDef(icon: "phone.badge.waveform", tint: .orange,
                    title: L("Call Recording Tones"), detail: L("Silence the disclosure beeps"),
                    destination: AnyView(CallToneTool())),
            ToolDef(icon: "checklist", tint: .gray,
                    title: L("Configuration Profiles"), detail: L("Edit restriction & supervision switches"),
                    destination: AnyView(ProfilesTool())),
        ])
        return items
    }

    private var utilityTools: [ToolDef] {
        [
            ToolDef(icon: "arrow.left.arrow.right", tint: .teal,
                    title: L("Transfer settings"), detail: L("Import or export settings and presets"),
                    destination: AnyView(SettingsTransfer())),
            ToolDef(icon: "text.alignleft", tint: .gray,
                    title: L("Session Log"), detail: L("What each operation did"),
                    destination: AnyView(LogView())),
        ]
    }

    // MARK: Filtering

    private func matches(_ tool: ToolDef) -> Bool {
        guard !toolQuery.isEmpty else { return true }
        return tool.title.localizedCaseInsensitiveContains(toolQuery)
            || tool.detail.localizedCaseInsensitiveContains(toolQuery)
    }

    private var filteredWallet: [ToolDef] { walletTools.filter(matches) }
    private var filteredSystem: [ToolDef] { systemTools.filter(matches) }
    private var filteredUtility: [ToolDef] { utilityTools.filter(matches) }

    @ViewBuilder
    private func row(_ tool: ToolDef) -> some View {
        if tool.enabled {
            NavigationLink {
                tool.destination
            } label: {
                ToolRow(icon: tool.icon, tint: tool.tint, title: tool.title, detail: tool.detail)
            }
            .themedCard()
        } else {
            // Greyed, non-navigable (e.g. MobileGestalt on iOS 26).
            ToolRow(icon: tool.icon, tint: tool.tint, title: tool.title, detail: tool.detail)
                .opacity(0.4)
                .themedCard()
                .allowsHitTesting(false)
        }
    }

    // MARK: Body

    var body: some View {
        List {
            if let update = updates.available, toolQuery.isEmpty {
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

            if !filteredWallet.isEmpty {
                Section(L("Wallet")) {
                    ForEach(filteredWallet) { row($0) }
                }
            }

            if !filteredSystem.isEmpty {
                Section(L("System")) {
                    ForEach(filteredSystem) { row($0) }
                }
            }

            if toolQuery.isEmpty {
                Section {
                    Button {
                        model.respring()
                    } label: {
                        ToolRow(icon: "arrow.triangle.2.circlepath", tint: .purple,
                                title: L("Refresh SpringBoard"),
                                detail: L("Reload the home screen to apply system changes"))
                    }
                    .themedCard()
                    ForEach(utilityTools) { row($0) }
                }
            } else if !filteredUtility.isEmpty {
                Section {
                    ForEach(filteredUtility) { row($0) }
                }
            }

            if toolQuery.isEmpty == false && filteredWallet.isEmpty && filteredSystem.isEmpty && filteredUtility.isEmpty {
                Section {
                    Text(L("No tools match your search."))
                        .foregroundStyle(.secondary)
                        .themedCard()
                }
            }
        }
        .navigationTitle(Brand.name)
        .themedScreenBackground(themeID)
        .toolbarBackground(.visible, for: .navigationBar)
        .searchable(text: $toolQuery, placement: .navigationBarDrawer(displayMode: .always), prompt: L("Search tools"))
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
