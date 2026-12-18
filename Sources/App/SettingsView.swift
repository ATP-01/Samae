// SPDX-License-Identifier: GPL-3.0-only
//
//  SettingsView.swift
//  Settings tab: appearance, language and About.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers
import PhotosUI

struct SettingsView: View {
    @EnvironmentObject private var updates: UpdateModel
    @EnvironmentObject private var model: AppModel
    @AppStorage(IconStyleSetting.key) private var useGlassIcons = true
    @AppStorage(PlistStore.reassertDefaultsKey) private var reassertWrites = false
    @AppStorage("Samae.language") private var language = ""   // "" = follow system
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @AppStorage(AppAppearance.key) private var appearance = AppAppearance.system.rawValue
    @AppStorage(ThemeStyle.cardColorKey) private var cardHex = ""
    @AppStorage(ThemeStyle.cardOpacityKey) private var cardOpacity = 0.8
    @AppStorage(ThemeStyle.bgVersionKey) private var bgVersion = 0
    @State private var bgPick: PhotosPickerItem?
    @State private var showRestart = false
    @State private var showCarrierPicker = false
    @State private var checkingUpdate = false
    @State private var upToDate = false

    /// Code → native display name. "" means follow the system language.
    private let languages: [(code: String, name: String)] = [
        ("", L("System Default")),
        ("en", "English"),
        ("ar", "العربية"),
        ("zh-Hans", "简体中文"),
        ("zh-Hant", "繁體中文"),
        ("ja", "日本語"),
        ("ru", "Русский"),
        ("fr", "Français"),
        ("de", "Deutsch"),
        ("es", "Español"),
        ("hi", "हिन्दी"),
    ]

    private var cardColorBinding: Binding<Color> {
        Binding(
            get: { Color(samaeHex: cardHex) ?? Color(.secondarySystemGroupedBackground) },
            set: { cardHex = $0.samaeHexRGB }
        )
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    BrandMark(size: 96)
                        .shadow(color: .black.opacity(0.15), radius: 10, y: 5)
                    Text(Brand.name)
                        .font(.largeTitle.weight(.bold))
                    Text(L("A toolbox for your iPhone"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.vertical, 14)
            }
            .themedCard()

            if Hotd0g.bundleMismatch() {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(L("Signature mismatch"), systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(L("The signed application-identifier does not match this app's bundle ID, so siriactionsd refuses the helper connection (4097). Re-sign with a profile whose App ID matches the bundle ID. The MCM token only covers MCM container paths such as the MobileGestalt cache; Library tools need the matching signature."))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text(Hotd0g.signingSummary())
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Label(L("Signing"), systemImage: "signature")
                }
                .themedCard()
            }

            Section {
                Button {
                    showCarrierPicker = true
                } label: {
                    ToolRow(icon: model.accessReady ? "checkmark.shield.fill" : "folder.badge.plus",
                            tint: model.accessReady ? .green : .orange,
                            title: model.accessReady ? L("Access Connected") : L("Set Up Access"),
                            detail: model.carrierDetail)
                }
                .sheet(isPresented: $showCarrierPicker) {
                    CarrierFolderPicker { url in
                        model.setCarrier(url)
                    }
                    .ignoresSafeArea()
                }
                Button {
                    model.testAccess()
                } label: {
                    ToolRow(icon: "stethoscope", tint: .blue,
                            title: L("Test Access"),
                            detail: L("Check the exploit against system folders"))
                }
                NavigationLink {
                    SandboxTokenView()
                } label: {
                    ToolRow(icon: "key.horizontal.fill", tint: .teal,
                            title: L("Sandbox Token"),
                            detail: L("Run under any Bundle ID with a blobswap token"))
                }
            } header: {
                Label(L("Access"), systemImage: "lock.open")
            } footer: {
                if !model.accessReady {
                    Text(L("Pick any folder under On My iPhone. Samae only uses its FileProvider identifier; its contents are never read."))
                        .font(.footnote)
                }
            }
            .themedCard()

            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(AppThemeStore.all) { theme in
                            Button {
                                themeID = theme.id
                            } label: {
                                VStack(spacing: 6) {
                                    Circle()
                                        .fill(LinearGradient(colors: theme.swatch,
                                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 52, height: 52)
                                        .shadow(color: theme.accent.opacity(themeID == theme.id ? 0.5 : 0.2),
                                                radius: themeID == theme.id ? 7 : 3, y: 2)
                                        .overlay(Circle().strokeBorder(themeID == theme.id ? theme.accent : .white.opacity(0.25),
                                                                       lineWidth: themeID == theme.id ? 3 : 1))
                                        .overlay(Image(systemName: "checkmark")
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundStyle(.white)
                                            .shadow(radius: 1)
                                            .opacity(themeID == theme.id ? 1 : 0))
                                        .padding(.top, 2)
                                    Text(L(theme.name))
                                        .font(.caption2.weight(themeID == theme.id ? .semibold : .regular))
                                        .foregroundStyle(themeID == theme.id ? .primary : .secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }
                Picker(selection: $appearance) {
                    ForEach(AppAppearance.allCases) { a in
                        Text(L(a.name)).tag(a.rawValue)
                    }
                } label: {
                    Text(L("Appearance"))
                }
                .pickerStyle(.segmented)
                ColorPicker(L("Card color"), selection: cardColorBinding, supportsOpacity: false)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(L("Card opacity"))
                        Spacer()
                        Text("\(Int(cardOpacity * 100))%").monospacedDigit().foregroundStyle(.secondary)
                    }
                    Slider(value: $cardOpacity, in: 0.2...1.0, step: 0.05)
                }
                if !cardHex.isEmpty || cardOpacity != 0.8 {
                    Button(L("Reset card style")) { cardHex = ""; cardOpacity = 0.8 }
                }
                PhotosPicker(selection: $bgPick, matching: .images) {
                    Label(ThemeStyle.hasBgPhoto ? L("Change background photo") : L("Choose background photo"),
                          systemImage: "photo")
                }
                .onChange(of: bgPick) { _, item in
                    guard let item else { return }
                    Task {
                        if let data = try? await item.loadTransferable(type: Data.self) {
                            ThemeStyle.saveBackground(data)
                            bgVersion += 1
                        }
                        bgPick = nil
                    }
                }
                if ThemeStyle.hasBgPhoto {
                    Button(role: .destructive) {
                        ThemeStyle.removeBackground(); bgVersion += 1
                    } label: {
                        Label(L("Remove background photo"), systemImage: "trash")
                    }
                }
            } header: {
                Label(L("Theme"), systemImage: "paintpalette")
            } footer: {
                Text(L("Accent color for Samae, with presets drawn from the app icon. Light/Dark applies to Samae only."))
                    .font(.footnote)
            }
            .themedCard()

            Section {
                Toggle(isOn: $useGlassIcons) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Glass tool icons"))
                        Text(L("Use Liquid Glass icon badges instead of the colored ones."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Label(L("Appearance"), systemImage: "paintbrush")
            } footer: {
                Text(L("Glass badges use native Liquid Glass on iOS 26+, with a translucent fallback on earlier versions."))
                    .font(.footnote)
            }
            .themedCard()

            Section {
                Toggle(isOn: $reassertWrites) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Re-assert tweak changes"))
                        Text(L("Writes GlobalPreferences tweaks several times so iOS can't revert them, and warns you if the system writes them back. Slower \u{2014} turn on only if changes don't stick."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Label(L("System Tweaks"), systemImage: "switch.2")
            }
            .themedCard()

            Section {
                Picker(selection: $language) {
                    ForEach(languages, id: \.code) { lang in
                        Text(lang.name).tag(lang.code)
                    }
                } label: {
                    Text(L("Language"))
                }
                .onChange(of: language) { _, newValue in
                    applyLanguage(newValue)
                    showRestart = true
                }
            } header: {
                Label(L("Language"), systemImage: "globe")
            } footer: {
                Text(L("Choose the app language. Restart the app to apply."))
                    .font(.footnote)
            }
            .themedCard()

            Section {
                Link(destination: Brand.paypal) {
                    Label(L("Donate via PayPal"), systemImage: "heart.fill")
                }
                Link(destination: Brand.github) {
                    Label {
                        Text(L("GitHub Repository"))
                    } icon: {
                        Image("GitHubMark")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 20, height: 20)
                            .foregroundStyle(Color(uiColor: .label))
                    }
                }
                Link(destination: Brand.issues) {
                    Label(L("Report an issue on GitHub"), systemImage: "exclamationmark.bubble")
                }
                Link(destination: Brand.discord) {
                    Label(L("Join the Discord"), systemImage: "bubble.left.and.bubble.right")
                }
            } header: {
                Label(L("Support"), systemImage: "hands.sparkles")
            } footer: {
                Text(L("Donations are optional and always appreciated. Use GitHub to report bugs, or Discord for help and updates."))
                    .font(.footnote)
            }
            .themedCard()

            Section {
                Button {
                    Task {
                        checkingUpdate = true
                        await updates.checkIfDue(force: true)
                        checkingUpdate = false
                        upToDate = updates.available == nil
                    }
                } label: {
                    HStack {
                        Label(L("Check for updates"), systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        if checkingUpdate { ProgressView() }
                    }
                }
                .disabled(checkingUpdate)
                if let update = updates.available {
                    Link(destination: update.url) {
                        Label(String(format: L("Update available: %@"), update.version), systemImage: "arrow.down.circle")
                    }
                }
            } footer: {
                Text(String(format: L("Current version: %@"), Brand.version))
            }
            .themedCard()

            Section {
                LabeledContent(L("Supported OS"), value: Brand.osRange)
                LabeledContent("iOS", value: UIDevice.current.systemVersion)
            }
            .themedCard()

            Section {
                NavigationLink {
                    DiagnosticsView()
                } label: {
                    Label(L("Diagnostics"), systemImage: "stethoscope")
                }
                NavigationLink {
                    CreditsView()
                } label: {
                    Label(L("Credits & Licenses"), systemImage: "text.book.closed")
                }
            }
            .themedCard()

            Section {
                Text(L("For learning and research. Rewriting system files is unofficial and may make Wallet, SpringBoard or call recording behave unexpectedly. Originals are backed up first, but use at your own risk."))
                    .font(.footnote).foregroundStyle(.secondary)
            } footer: {
                aboutFooter
            }
            .themedCard()
        }
        .navigationTitle(L("Settings"))
        .themedScreenBackground(themeID)
        .alert(L("Access"), isPresented: Binding(
            get: { model.accessTestResult != nil || model.carrierError != nil },
            set: { if !$0 { model.accessTestResult = nil; model.carrierError = nil } }
        )) {
            Button(L("OK")) { model.accessTestResult = nil; model.carrierError = nil }
        } message: {
            Text(model.accessTestResult ?? model.carrierError ?? "")
        }
        .alert(L("You’re up to date."), isPresented: $upToDate) {
            Button(L("OK"), role: .cancel) {}
        }
        .alert(L("Restart required"), isPresented: $showRestart) {
            Button(L("OK"), role: .cancel) {}
        } message: {
            Text(L("Change the language, then quit and reopen the app."))
        }
    }

    private var aboutFooter: some View {
        let year = Calendar.current.component(.year, from: .now)
        return VStack(spacing: 8) {
            Text("Version: \(Brand.version) (\(Brand.build))")
                .foregroundStyle(.secondary)
            Text("Samae is developed and modified by Mikasa-san")
                .foregroundStyle(.secondary.opacity(0.7))
            Text("\u{00A9} \(String(year)) \(Brand.developer). All rights reserved.")
                .foregroundStyle(.secondary.opacity(0.5))
        }
        .font(.caption)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    /// Overrides the app's localization by writing AppleLanguages. Takes effect
    /// on the next launch. Empty code clears the override (follow the system).
    private func applyLanguage(_ code: String) {
        if code.isEmpty {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([code], forKey: "AppleLanguages")
        }
    }
}

private struct CarrierFolderPicker: UIViewControllerRepresentable {
    let onPick: @MainActor (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: @MainActor (URL) -> Void
        private var completed = false

        init(onPick: @escaping @MainActor (URL) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard !completed, let url = urls.first else { return }
            completed = true
            onPick(url)
        }
    }
}
