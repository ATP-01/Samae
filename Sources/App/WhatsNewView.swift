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

    /// Highlights for the latest release. Update alongside the GitHub changelog.
    static var items: [WhatsNewItem] {
        [
            WhatsNewItem(icon: "film", title: L("Video wallpapers"),
                         detail: L("Import a short video and turn it into a PosterBoard wallpaper.")),
            WhatsNewItem(icon: "square.on.square", title: L("Manage installed wallpapers"),
                         detail: L("Delete wallpapers one at a time or clear them all, with duplicates prevented.")),
            WhatsNewItem(icon: "rectangle.topthird.inset.filled", title: L("Reset status bar"),
                         detail: L("Fully delete the status bar override in one tap.")),
            WhatsNewItem(icon: "wifi", title: L("New Wi-Fi & SpringBoard keys"),
                         detail: L("Added Wi-Fi UI options and more status bar, display and developer toggles.")),
            WhatsNewItem(icon: "sparkles", title: L("Glass icons by default"),
                         detail: L("Tool icons now use Liquid Glass out of the box.")),
        ]
    }
}

struct WhatsNewView: View {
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
            }
            .navigationTitle(L("What\u{2019}s New"))
            .navigationBarTitleDisplayMode(.inline)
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
