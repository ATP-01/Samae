// SPDX-License-Identifier: GPL-3.0-only
//
//  SettingsView.swift
//  Settings tab: appearance, language and About.
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var updates: UpdateModel
    @AppStorage(IconStyleSetting.key) private var useGlassIcons = false
    @AppStorage("Samae.language") private var language = ""   // "" = follow system
    @State private var showRestart = false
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
    ]

    var body: some View {
        List {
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
                NavigationLink {
                    AboutView()
                } label: {
                    Label(L("About"), systemImage: "info.circle")
                }
            }
        }
        .navigationTitle(L("Settings"))
        .alert(L("You’re up to date."), isPresented: $upToDate) {
            Button(L("OK"), role: .cancel) {}
        }
        .alert(L("Restart required"), isPresented: $showRestart) {
            Button(L("OK"), role: .cancel) {}
        } message: {
            Text(L("Change the language, then quit and reopen the app."))
        }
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
