// SPDX-License-Identifier: GPL-3.0-only
//
//  ToolsView.swift
//  The Tools home: one row per tool.
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit

struct ToolsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var updates: UpdateModel
    @State private var showCarrierPicker = false

    var body: some View {
        List {
            if let update = updates.available {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Image(systemName: "arrow.down.circle.fill")
                                .font(.title2).foregroundStyle(.tint)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(String(format: L("Update available: %@"), update.version))
                                    .font(.headline)
                                Text(String(format: L("You have %@. Tap to view the release."), Brand.version))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        HStack {
                            Link(destination: update.url) {
                                Label(L("Get update"), systemImage: "arrow.up.right.square")
                            }
                            .buttonStyle(.borderedProminent)
                            Spacer()
                            Button(L("Dismiss")) { updates.dismiss() }
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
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

            Section(L("Wallet")) {
                NavigationLink {
                    WalletCardTool()
                } label: {
                    ToolRow(icon: "creditcard", tint: .green,
                            title: L("Wallet Card Face"),
                            detail: L("Replace pass artwork"))
                }
            }

            Section(L("System")) {
                NavigationLink {
                    LockScreenTool(refreshSpringBoard: { model.respring() })
                } label: {
                    ToolRow(icon: "circle.grid.3x3.fill", tint: .purple,
                            title: "Passcode Theme",
                            detail: "Customize system passcode key artwork")
                }
                NavigationLink {
                    DialerThemeTool()
                } label: {
                    ToolRow(icon: "circle.grid.cross.fill", tint: .green,
                            title: L("Dialer Theme"),
                            detail: L("Replace the Phone dialpad key artwork"))
                }
                NavigationLink {
                    ResolutionTool()
                } label: {
                    ToolRow(icon: "rectangle.ratio.3.to.4", tint: .indigo,
                            title: L("Change Resolution"),
                            detail: L("Set a custom render resolution"))
                }
                NavigationLink {
                    PosterTool()
                } label: {
                    ToolRow(icon: "photo.on.rectangle.angled", tint: .cyan,
                            title: L("Wallpapers"),
                            detail: L("Apply PosterBoard .tendies packs"))
                }
                NavigationLink {
                    IconThemeTool()
                } label: {
                    ToolRow(icon: "app.badge.checkmark", tint: .pink,
                            title: L("Custom App Icons"),
                            detail: L("Replace icons & auto-hide originals"))
                }
                NavigationLink {
                    BadgeTool()
                } label: {
                    ToolRow(icon: "app.badge", tint: .red,
                            title: L("App Badges"),
                            detail: L("Customize or clear Home Screen red badges"))
                }
                NavigationLink {
                    StatusBarTool()
                } label: {
                    ToolRow(icon: "cellularbars", tint: .blue,
                            title: L("Status Bar"),
                            detail: L("Carrier, battery and bars (dual-SIM)"))
                }
                NavigationLink {
                    SpringBoardTool(domains: [.camera], titleKey: "Camera")
                } label: {
                    ToolRow(icon: "camera.aperture", tint: .teal,
                            title: L("Camera"),
                            detail: L("Hidden camera switches"))
                }
                NavigationLink {
                    SpringBoardTool(domains: [.springboard, .globalPreferences, .sharingd, .coreAnimation, .safari, .pasteboard, .accessibility, .coreMotion, .appStore, .backboardd, .wifiUI], titleKey: "System Tweaks")
                } label: {
                    ToolRow(icon: "switch.2", tint: .indigo,
                            title: L("System Tweaks"),
                            detail: L("Hidden preference toggles"))
                }
                NavigationLink {
                    LiquidGlassTool()
                } label: {
                    ToolRow(icon: "circle.hexagongrid.fill", tint: .pink,
                            title: L("Liquid Glass"),
                            detail: L("Enable the X (Twitter) glass redesign"))
                }
                NavigationLink {
                    SystemActionsView()
                } label: {
                    ToolRow(icon: "wrench.and.screwdriver.fill", tint: .brown,
                            title: L("System Actions"),
                            detail: L("Screen Time & watchOS compatibility"))
                }
                NavigationLink {
                    CleanerView()
                } label: {
                    ToolRow(icon: "sparkles", tint: .mint,
                            title: L("Cleaner"),
                            detail: L("Free app caches and logs"))
                }
                NavigationLink {
                    CarPlayWallpaperTool()
                } label: {
                    ToolRow(icon: "car.fill", tint: .blue,
                            title: L("CarPlay Wallpaper"),
                            detail: L("Replace the CarPlay wallpapers"))
                }
                NavigationLink {
                    CallToneTool()
                } label: {
                    ToolRow(icon: "phone.badge.waveform", tint: .orange,
                            title: L("Call Recording Tones"),
                            detail: L("Silence the disclosure beeps"))
                }
                NavigationLink {
                    ProfilesTool()
                } label: {
                    ToolRow(icon: "checklist", tint: .gray,
                            title: L("Configuration Profiles"),
                            detail: L("Edit restriction & supervision switches"))
                }
            }

            Section {
                Button {
                    model.respring()
                } label: {
                    ToolRow(icon: "arrow.triangle.2.circlepath", tint: .purple,
                            title: L("Refresh SpringBoard"),
                            detail: L("Reload the home screen to apply system changes"))
                }
                NavigationLink {
                    SettingsTransfer()
                } label: {
                    ToolRow(icon: "arrow.left.arrow.right", tint: .teal,
                            title: L("Transfer settings"),
                            detail: L("Import or export settings and presets"))
                }
                NavigationLink {
                    LogView()
                } label: {
                    ToolRow(icon: "text.alignleft", tint: .gray,
                            title: L("Session Log"),
                            detail: L("What each operation did"))
                }
            }
        }
        .navigationTitle(Brand.name)
        .alert(L("Access"), isPresented: Binding(
            get: { model.accessTestResult != nil || model.carrierError != nil },
            set: { if !$0 { model.accessTestResult = nil; model.carrierError = nil } }
        )) {
            Button(L("OK")) { model.accessTestResult = nil; model.carrierError = nil }
        } message: {
            Text(model.accessTestResult ?? model.carrierError ?? "")
        }
    }
}

struct ToolRow: View {
    let icon: String
    let tint: Color
    let title: String
    let detail: String
    @AppStorage(IconStyleSetting.key) private var useGlassIcons = true

    var body: some View {
        HStack(spacing: 12) {
            iconBadge
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    @ViewBuilder
    private var iconBadge: some View {
        if useGlassIcons {
            // Liquid Glass badge: a translucent glass surface tinted by the tool.
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .samaeGlassSurface(cornerRadius: 8, tint: tint.opacity(0.35))
        } else {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}


/// Folder picker for the blobswap carrier. Uses UIDocumentPickerViewController
/// directly (`asCopy: false`) instead of SwiftUI's `.fileImporter`, so the
/// folder chosen under "On My iPhone" keeps its FileProvider identifier. The
/// SwiftUI importer can return a URL whose bookmark lacks that identifier,
/// which makes Hotd0g.saveCarrier reject an otherwise valid carrier folder.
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
