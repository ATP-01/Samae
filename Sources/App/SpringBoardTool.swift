// SPDX-License-Identifier: GPL-3.0-only
//
//  SpringBoardTool.swift
//

import SwiftUI
import UIKit

struct SpringBoardTool: View {
    @EnvironmentObject private var model: SpringBoardModel
    @EnvironmentObject private var app: AppModel
    var domains: Set<PlistDomain> = [.springboard, .globalPreferences]
    var titleKey: String = "System Tweaks"

    var body: some View {
        List {
            ForEach(SBCatalog.availableGroups(for: domains), id: \.self) { group in
                Section {
                    ForEach(SBCatalog.tweaks(in: group, domains: domains)) { tweak in
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle(isOn: binding(for: tweak.key)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L(tweak.titleKey))
                                    Text(L(tweak.detailKey))
                                        .font(.caption).foregroundStyle(.secondary)
                                    if tweak.internalOnly {
                                        Text(L("iOS 27 gates this key to internal builds; customer builds may ignore it."))
                                            .font(.caption2).foregroundStyle(.orange)
                                    }
                                    if tweak.domain == .springboard && !SBCatalog.springboardDomainWritable {
                                        Text(L("iOS 27 may ignore SpringBoard writes from a sandboxed app — test and verify it sticks."))
                                            .font(.caption2).foregroundStyle(.orange)
                                    }
                                }
                            }
                            if let spec = tweak.slider, model.state[tweak.key] == true {
                                HStack {
                                    Slider(value: sliderBinding(for: tweak.key, spec: spec),
                                           in: spec.minValue...spec.maxValue, step: spec.step)
                                    Text("\(Int((model.sliderValues[tweak.key] ?? spec.defaultValue).rounded())) \(L(spec.unitKey))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                        .frame(width: 54, alignment: .trailing)
                                }
                            }
                        }
                    }
                } header: {
                    Text(L(group))
                } footer: {
                    if group == "Experimental" {
                        Text(L("These keys are from iOS 27.3. They are unlocked here for every user to try, but may have no effect on earlier versions."))
                            .foregroundStyle(.orange)
                    }
                }
            }

            Section {
                Button {
                    openReduceMotionSettings()
                } label: {
                    Label(L("Open Reduce Motion settings"), systemImage: "arrow.up.forward.app")
                }
            } footer: {
                Text(L("If a tweak doesn’t take effect after Apply: apply it, open Reduce Motion, turn it on then off, and reboot your device."))
            }

            Section {
                if model.hasBackup(for: domains) {
                    Button(role: .destructive) {
                        Task { await model.restoreOriginal(domains: domains) }
                    } label: {
                        Label(L("Restore original preferences"), systemImage: "arrow.uturn.backward")
                    }
                    .disabled(model.busy)
                }
            }
        }
        .navigationTitle(L(titleKey))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Apply")) { Task { await model.apply(domains: domains) } }
                    .fontWeight(.semibold)
                    .disabled(model.busy || !model.isDirty(for: domains))
            }
        }
        .task { await model.load() }
        .overlay { if model.busy { BusyOverlay(title: model.busyTitle, log: model.log) } }
        .animation(.easeInOut(duration: 0.18), value: model.busy)
        .alert(Brand.name, isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil; model.suggestRespring = false } }
        )) {
            if model.suggestRespring {
                Button(L("Refresh SpringBoard")) { model.alertMessage = nil; model.suggestRespring = false; app.respring() }
                Button(L("Later"), role: .cancel) { model.alertMessage = nil; model.suggestRespring = false }
            } else {
                Button(L("OK")) { model.alertMessage = nil }
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }

    private func sliderBinding(for key: String, spec: SBSliderSpec) -> Binding<Double> {
        Binding(
            get: { model.sliderValues[key] ?? spec.defaultValue },
            set: { model.sliderValues[key] = $0 }
        )
    }

    private func openReduceMotionSettings() {
        guard let motion = URL(string: "prefs:root=ACCESSIBILITY&path=MOTION_TITLE") else { return }
        UIApplication.shared.open(motion, options: [:]) { ok in
            if !ok, let fallback = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(fallback)
            }
        }
    }

    private func binding(for key: String) -> Binding<Bool> {
        Binding(
            get: { model.state[key] ?? false },
            set: { model.state[key] = $0 }
        )
    }
}
