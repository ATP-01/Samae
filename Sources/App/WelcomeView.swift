// SPDX-License-Identifier: GPL-3.0-only
//
//  WelcomeView.swift
//  First-run introduction and disclaimer.
//

import SwiftUI

struct WelcomeView: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    let onContinue: () -> Void

    var body: some View {
        let theme = AppThemeStore.theme(for: themeID)
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        BrandMark(size: 52)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("Welcome to Samae")).font(.title3.bold())
                            Text(L("A toolbox for your iPhone")).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                }
                .themedCard()

                Section(L("What it does")) {
                    featureRow("creditcard", .green, L("Wallet Card Face"),
                               L("Replace pass artwork"))
                    featureRow("switch.2", .indigo, L("System Tweaks"),
                               L("Hidden preference toggles"))
                    featureRow("square.on.square.dashed", .blue, L("UIKit"),
                               L("Private UIKit keys, per-app or global"))
                    featureRow("circle.hexagongrid.fill", .pink, L("Liquid Glass"),
                               L("Glass switches for the system and X"))
                    featureRow("app.badge.checkmark", .pink, L("Icon Themes"),
                               L("Theme your app icons & auto-hide originals"))
                    featureRow("app.badge", .red, L("App Badges"),
                               L("Customize or clear Home Screen red badges"))
                    featureRow("cellularbars", .blue, L("Status Bar"),
                               L("Carrier, battery and bars (dual-SIM)"))
                    featureRow("photo.on.rectangle.angled", .cyan, L("Wallpapers"),
                               L("Apply PosterBoard .tendies packs"))
                    featureRow("rectangle.ratio.3.to.4", .indigo, L("Change Resolution"),
                               L("Set a custom render resolution"))
                    featureRow("photo.on.rectangle", .pink, L("App Launch Images"),
                               L("Replace per-app launch artwork"))
                    featureRow("speaker.wave.2", .teal, L("App Sound Files"),
                               L("Replace per-app bundled sounds"))
                    featureRow("phone.badge.waveform", .orange, L("Call Recording Tones"),
                               L("Silence the disclosure beeps"))
                    featureRow("cpu", .mint, L("MobileGestalt"),
                               L("Device capability flags (iOS 26 – 27.3 b1)"))
                    featureRow("arrow.down.circle.dotted", .orange, L("OTA Update"),
                               L("Block or restore iOS software updates"))
                    featureRow("sparkles", .mint, L("Cleaner"),
                               L("Free app caches and logs"))
                    featureRow("checklist", .gray, L("Configuration Profiles"),
                               L("Edit restriction & supervision switches"))
                }
                .themedCard()

                Section(L("Compatibility")) {
                    LabeledContent(L("Supported"), value: Brand.osRange)
                    LabeledContent("iOS", value: UIDevice.current.systemVersion)
                    Text(L("No pairing file, no computer and no jailbreak. A plain self-signed certificate is enough; the Siri entitlement is optional. Available features vary by iOS version, device and signing."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .themedCard()

                Section(L("Before you start")) {
                    Text(L("Back up your device before making changes. Modifying system files carries a risk of SpringBoard crashes, Recovery Mode, or data loss."))
                    Text(L("Some changes only take effect after you force-quit the affected app or restart the device."))
                    Text(L("These are unofficial changes to system files. Use only on a device you own, and you assume all risk. The developer is not responsible for bootloops or data loss."))
                    Text(L("This software is provided as-is without warranty, under the GNU GPL v3."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .themedCard()
            }
            .navigationTitle(L("Welcome"))
            .navigationBarTitleDisplayMode(.inline)
            .themedScreenBackground(themeID)
            .toolbarBackground(.visible, for: .navigationBar)
            .safeAreaInset(edge: .bottom) {
                Button(action: onContinue) {
                    Text(L("Continue"))
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .samaeGlassCapsule(interactive: true, tint: theme.accent)
                }
                .buttonStyle(.plain)
                .padding(.horizontal)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
            }
        }
        .tint(theme.accent)
        .interactiveDismissDisabled()
    }

    private func featureRow(_ icon: String, _ tint: Color, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .samaeGlassSurface(cornerRadius: 8, tint: tint.opacity(0.35))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.medium))
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
