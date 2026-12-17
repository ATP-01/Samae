// SPDX-License-Identifier: GPL-3.0-only
//
//  LiquidGlassTool.swift
//  Turns on the X (Twitter) Liquid Glass redesign by editing the app's local
//  config. Data-layer only — no injection, no re-signing. Quit X fully first,
//  then force-restart the device.
//

import SwiftUI

struct LiquidGlassTool: View {
    @StateObject private var store = GlassStore()

    var body: some View {
        List {
            switch store.phase {
            case .idle, .checking:
                Section {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text(L("Checking installed apps…")).foregroundStyle(.secondary)
                    }
                }
            case .needsAccess:
                Section {
                    Label(L("File access isn't set up yet."), systemImage: "lock.trianglebadge.exclamationmark")
                        .foregroundStyle(.orange)
                    Text(L("Open Tools → Set Up Access and pick any folder under On My iPhone, or import a Sandbox Token. Samae tries to find one automatically first."))
                        .font(.footnote).foregroundStyle(.secondary)
                } header: {
                    Label(L("Liquid Glass"), systemImage: "circle.hexagongrid.fill")
                }
            case .ready:
                Section {
                    Text(L("Fully quit X before toggling, then force-restart your device so the system doesn't write the old values back."))
                        .font(.footnote).foregroundStyle(.secondary)
                } header: {
                    Label(L("Liquid Glass"), systemImage: "circle.hexagongrid.fill")
                }
                Section(store.name) {
                    if store.available {
                        Toggle(isOn: Binding(
                            get: { store.enabled },
                            set: { v in Task { await store.setEnabled(v) } })) {
                            HStack(spacing: 12) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .frame(width: 28, height: 28)
                                    .samaeGlassSurface(cornerRadius: 7, tint: .primary.opacity(0.25))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.name).foregroundStyle(.primary)
                                    if !store.detail.isEmpty {
                                        Text(store.detail).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .disabled(store.busy)
                    } else {
                        Text(L("X not found, or never signed in.")).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(L("Liquid Glass"))
        .task { if store.phase == .idle { await store.bootstrap() } }
        .refreshable { await store.bootstrap() }
        .alert(L("Liquid Glass"), isPresented: Binding(
            get: { store.message != nil || store.errorText != nil },
            set: { if !$0 { store.message = nil; store.errorText = nil } }
        )) {
            Button(L("OK")) { store.message = nil; store.errorText = nil }
        } message: {
            Text(store.errorText ?? store.message ?? "")
        }
    }
}
