// SPDX-License-Identifier: GPL-3.0-only
//
//  SettingsView.swift
//  Settings tab: appearance, language and About.
//

import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var updates: UpdateModel
    @EnvironmentObject private var model: AppModel
    @AppStorage(IconStyleSetting.key) private var useGlassIcons = true
    @AppStorage(PlistStore.reassertDefaultsKey) private var reassertWrites = false
    @AppStorage("Samae.language") private var language = ""   // "" = follow system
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

            Section {
                LabeledContent(L("Supported OS"), value: Brand.osRange)
                LabeledContent("iOS", value: UIDevice.current.systemVersion)
            }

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

            Section {
                Text(L("For learning and research. Rewriting system files is unofficial and may make Wallet, SpringBoard or call recording behave unexpectedly. Originals are backed up first, but use at your own risk."))
                    .font(.footnote).foregroundStyle(.secondary)
            } footer: {
                aboutFooter
            }
        }
        .navigationTitle(L("Settings"))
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
