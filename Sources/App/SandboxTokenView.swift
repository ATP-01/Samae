// SPDX-License-Identifier: GPL-3.0-only
//
//  SandboxTokenView.swift
//  Import sandbox-extension tokens (blobswap hotd0g helper) so the app can
//  run under any Bundle ID without the exact profile App ID.
//

import SwiftUI
import UIKit

struct SandboxTokenView: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @State private var paths: [String] = Hotd0g.activeTokenPaths
    @State private var statusMessage: String?

    var body: some View {
        List {
            Section {
                Button {
                    pasteFromClipboard()
                } label: {
                    Label(L("Paste Token from Clipboard"), systemImage: "doc.on.clipboard")
                }
                if !paths.isEmpty {
                    Button(role: .destructive) {
                        Hotd0g.clearImportedTokens()
                        paths = []
                        statusMessage = L("Imported tokens cleared.")
                    } label: {
                        Label(L("Clear Imported Tokens"), systemImage: "trash")
                    }
                }
            } header: {
                Text(L("Activation Helper"))
            } footer: {
                Text(L("Paste a sandbox token copied from the blobswap hotd0g helper so Samae can run with any Bundle ID without needing the exact profile App ID."))
            }
            .themedCard()

            if !paths.isEmpty {
                Section(L("Active Token Paths")) {
                    ForEach(paths, id: \.self) { p in
                        Text(p)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                }
                .themedCard()
            }

            Section {
                Link(destination: URL(string: "https://github.com/YangJiiii/blobswap")!) {
                    Label("YangJiiii / blobswap", systemImage: "arrow.up.right.square")
                }
            }
            .themedCard()
        }
        .navigationTitle(L("Sandbox Token (blobswap)"))
        .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
        .onAppear { paths = Hotd0g.activeTokenPaths }
        .alert(Brand.name, isPresented: Binding(
            get: { statusMessage != nil },
            set: { if !$0 { statusMessage = nil } }
        )) {
            Button(L("OK")) { statusMessage = nil }
        } message: {
            Text(statusMessage ?? "")
        }
    }

    private func pasteFromClipboard() {
        guard let raw = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            statusMessage = L("Clipboard is empty.")
            return
        }
        let result = Hotd0g.importTokens(raw)
        paths = Hotd0g.activeTokenPaths
        statusMessage = result.consumed > 0
            ? L("Token imported and activated.")
            : L("Invalid or expired sandbox token.")
    }
}
