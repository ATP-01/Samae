// SPDX-License-Identifier: GPL-3.0-only
//
//  MobileGestaltTool.swift
//  Edit MobileGestalt capability flags (iOS 26.0 – 27.3 beta 1). A full restart
//  is required after Apply; a respring is not enough.
//

import SwiftUI

@MainActor
final class MGModel: ObservableObject {
    @Published var enabled: [String: Bool] = [:]
    @Published var region = false
    @Published var prodType = ""
    @Published var busy = false
    @Published var loaded = false
    @Published var log: [String] = []
    @Published var alert: String?
    @Published var hasBackup = false
    @Published var confirmRestore = false

    func binding(for key: String) -> Binding<Bool> {
        Binding(get: { self.enabled[key] ?? false },
                set: { self.enabled[key] = $0 })
    }

    func load() async {
        let extra = await Task.detached(priority: .userInitiated) { MobileGestaltStore.cacheExtra() }.value
        var en: [String: Bool] = [:]
        for g in MGGroup.allCases {
            for t in MobileGestalt.tweaks(in: g) {
                en[t.key] = (extra[t.key] as? NSNumber)?.intValue == 1
            }
        }
        enabled = en
        region = extra[MobileGestalt.regionCode] != nil
        prodType = extra[MobileGestalt.prodType] as? String ?? ""
        hasBackup = MobileGestaltStore.hasBackup
        loaded = true
    }

    func restore() async {
        guard !busy else { return }
        busy = true; log = []
        let result: Result<Bool, Error> = await Task.detached(priority: .userInitiated) {
            do {
                let ok = try MobileGestaltStore.restore { line in
                    SamaeLog.shared.append("[gestalt] " + line)
                }
                return .success(ok)
            } catch {
                return .failure(error)
            }
        }.value
        busy = false
        switch result {
        case .success(true):
            alert = L("Restored to the original values. Power your device fully off and on to load the change.")
        case .success(false):
            alert = L("Restore didn\'t stick. This build no longer allows MobileGestalt edits.")
        case .failure(let e):
            alert = L("Couldn\'t restore: ") + "\(e.localizedDescription)"
        }
        await load()
    }

    func apply() async {
        guard !busy else { return }
        busy = true; log = []
        let en = enabled, reg = region, pt = prodType
        let result: Result<Bool, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var set: [String: Any] = [:]
                for g in MGGroup.allCases {
                    for t in MobileGestalt.tweaks(in: g) where en[t.key] == true {
                        set[t.key] = 1
                        for c in t.companions { set[c] = 1 }
                    }
                }
                if reg {
                    set[MobileGestalt.regionCode] = "LL"
                    set[MobileGestalt.regionSysconfig] = "LL/A"
                }
                if !pt.isEmpty { set[MobileGestalt.prodType] = pt }
                let remove = MobileGestalt.managedKeys.subtracting(set.keys)
                let ok = try MobileGestaltStore.apply(set: set, remove: remove) { line in
                    SamaeLog.shared.append("[gestalt] " + line)
                }
                return .success(ok)
            } catch {
                return .failure(error)
            }
        }.value
        busy = false
        switch result {
        case .success(true):
            alert = L("Applied. Power your device fully off and on to load the change — a respring is not enough.")
        case .success(false):
            alert = L("The change didn't stick. This build (likely iOS 27.3 beta 2 or later) no longer allows MobileGestalt edits.")
        case .failure(let e):
            alert = L("Couldn't apply: ") + "\(e.localizedDescription)"
        }
        await load()
    }
}

struct MobileGestaltTool: View {
    @StateObject private var model = MGModel()

    var body: some View {
        List {
            Section {
                Text(L("Edits the device capability cache (MobileGestalt). Changes need a full power-off restart, not a respring. Spoofing values your device doesn't really support may cause glitches."))
                    .font(.footnote).foregroundStyle(.secondary)
            }

            ForEach(MGGroup.allCases) { group in
                Section(L(group.rawValue)) {
                    ForEach(MobileGestalt.tweaks(in: group)) { tweak in
                        Toggle(isOn: model.binding(for: tweak.key)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L(tweak.titleKey))
                                Text(L(tweak.detailKey)).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .disabled(model.busy || !model.loaded)
                    }
                }
            }

            Section {
                Toggle(isOn: $model.region) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("Unlock region restrictions"))
                        Text(L("Sets RegionCode to LL (US), lifting region limits.")).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .disabled(model.busy || !model.loaded)
            } header: {
                Text(L("Region"))
            }

            Section {
                Picker(L("Model identifier"), selection: $model.prodType) {
                    Text(L("Off")).tag("")
                    ForEach(MobileGestalt.productTypes, id: \.self) { id in
                        Text(id).tag(id)
                    }
                }
                .disabled(model.busy || !model.loaded)
            } header: {
                Text(L("Spoof ProductType"))
            } footer: {
                Text(L("Reports a different device model identifier. Use with care."))
                    .font(.footnote)
            }

            Section {
                if model.hasBackup {
                    Button(role: .destructive) {
                        model.confirmRestore = true
                    } label: {
                        Label(L("Restore original values"), systemImage: "arrow.uturn.backward")
                    }
                    .disabled(model.busy || !model.loaded)
                } else {
                    Label(L("No backup yet"), systemImage: "externaldrive.badge.xmark")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text(L("Backup"))
            } footer: {
                Text(L("A backup of your original MobileGestalt values is saved automatically before the first change. Restore brings them back."))
                    .font(.footnote)
            }
        }
        .navigationTitle(L("MobileGestalt"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Apply")) { Task { await model.apply() } }
                    .fontWeight(.semibold)
                    .disabled(model.busy || !model.loaded)
            }
        }
        .overlay { if model.busy { BusyOverlay(title: L("Applying…"), log: model.log) } }
        .task { await model.load() }
        .alert(L("MobileGestalt"), isPresented: Binding(
            get: { model.alert != nil }, set: { if !$0 { model.alert = nil } }
        )) {
            Button(L("OK")) { model.alert = nil }
        } message: {
            Text(model.alert ?? "")
        }
        .alert(L("Restore original values?"), isPresented: $model.confirmRestore) {
            Button(L("Cancel"), role: .cancel) { }
            Button(L("Restore"), role: .destructive) { Task { await model.restore() } }
        } message: {
            Text(L("This reverts every MobileGestalt change back to how your device was before Samae edited it. A power-off restart is required."))
        }
    }
}
