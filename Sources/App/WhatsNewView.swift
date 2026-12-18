// SPDX-License-Identifier: GPL-3.0-only
//
//  WhatsNewView.swift
//  Shown once on the first launch after the app is updated to a new version.
//  Highlights mirror the GitHub release changelog for the current version.
//

import SwiftUI

struct WhatsNewItem: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let detail: String
}

enum WhatsNew {
    /// Marketing version from the bundle (CFBundleShortVersionString).
    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    // Decoded shape of changelog.json in the app bundle.
    private struct FileItem: Decodable { let icon: String; let title: String; let detail: String }
    private struct VersionEntry: Decodable { let version: String; let items: [FileItem] }
    private struct Changelog: Decodable { let versions: [VersionEntry] }

    /// Loads and decodes changelog.json once.
    private static let changelog: Changelog? = {
        guard let url = Bundle.main.url(forResource: "changelog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(Changelog.self, from: data)
        else { return nil }
        return decoded
    }()

    /// The highlights to show for a version (defaults to the current one),
    /// read from changelog.json and localized at display time. Falls back to
    /// the newest entry if the exact version is not listed.
    static func items(for version: String = currentVersion) -> [WhatsNewItem] {
        guard let file = changelog, !file.versions.isEmpty else { return [] }
        let entry = file.versions.first { $0.version == version } ?? file.versions.first
        return (entry?.items ?? []).map {
            WhatsNewItem(icon: $0.icon, title: L($0.title), detail: L($0.detail))
        }
    }

    /// Highlights for the current version.
    static var items: [WhatsNewItem] { items(for: currentVersion) }
}

struct WhatsNewView: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    let version: String
    let onContinue: () -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        BrandMark(size: 52)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L("What\u{2019}s New")).font(.title3.bold())
                            Text(String(format: L("Version %@"), version))
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                }
                .themedCard()

                Section {
                    ForEach(WhatsNew.items) { item in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: item.icon)
                                .font(.title3).foregroundStyle(.blue).frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(.subheadline.weight(.medium))
                                Text(item.detail).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
                .themedCard()
            }
            .navigationTitle(L("What\u{2019}s New"))
            .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
            .safeAreaInset(edge: .bottom) {
                Button(action: onContinue) {
                    Text(L("Continue")).fontWeight(.semibold).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding()
                .background(.regularMaterial)
            }
        }
        .interactiveDismissDisabled()
    }
}
