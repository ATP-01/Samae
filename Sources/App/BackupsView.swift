// SPDX-License-Identifier: GPL-3.0-only
//
//  BackupsView.swift
//  Originals backed up before each change, across tools.
//

import SwiftUI

struct BackupsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var springboard: SpringBoardModel
    @EnvironmentObject private var statusBar: StatusBarModel
    @EnvironmentObject private var tones: ToneModel
    @State private var confirmRestore: BackupEntry?
    @AppStorage(AppThemeStore.key) private var themeID = "default"

    var body: some View {
        List {
            if !model.backups.isEmpty {
                Section(L("Wallet Card Face")) {
                    ForEach(model.backups) { entry in
                        BackupRow(entry: entry) {
                            confirmRestore = entry
                        } onDelete: {
                            model.deleteBackup(entry)
                        }
                    }
                }
                .themedCard()
            }

            if statusBar.hasBackup {
                Section(L("Status Bar")) {
                    Button {
                        Task { await statusBar.restoreOriginal() }
                    } label: {
                        Label(L("Restore original status bar"), systemImage: "arrow.uturn.backward")
                    }
                    .disabled(statusBar.busy)
                }
                .themedCard()
            }

            if springboard.hasBackup(for: [.camera]) {
                Section(L("Camera")) {
                    Button {
                        Task { await springboard.restoreOriginal(domains: [.camera]) }
                    } label: {
                        Label(L("Restore original preferences"), systemImage: "arrow.uturn.backward")
                    }
                    .disabled(springboard.busy)
                }
                .themedCard()
            }

            if springboard.hasBackup(for: [.springboard, .globalPreferences]) {
                Section(L("System Tweaks")) {
                    Button {
                        Task { await springboard.restoreOriginal(domains: [.springboard, .globalPreferences]) }
                    } label: {
                        Label(L("Restore original preferences"), systemImage: "arrow.uturn.backward")
                    }
                    .disabled(springboard.busy)
                }
                .themedCard()
            }

            if tones.hasBackup {
                Section(L("Call Recording Tones")) {
                    Button {
                        Task { await tones.restore() }
                    } label: {
                        Label(L("Restore original tones"), systemImage: "arrow.uturn.backward")
                    }
                    .disabled(tones.busy || tones.locked == true)
                }
                .themedCard()
            }

            if model.backups.isEmpty && !statusBar.hasBackup && !springboard.hasBackup && !tones.hasBackup {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 32, weight: .light))
                            .foregroundStyle(.secondary)
                        Text(L("No backups yet")).font(.headline)
                        Text(L("Every change backs up the original file here first."))
                            .font(.footnote).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .listRowBackground(Color.clear)
                }
                .themedCard()
            }
        }
        .navigationTitle(L("Backups"))
        .themedScreenBackground(themeID)
        .confirmationDialog(L("Restore this card?"), isPresented: Binding(
            get: { confirmRestore != nil },
            set: { if !$0 { confirmRestore = nil } }
        ), titleVisibility: .visible) {
            Button(L("Restore")) {
                if let entry = confirmRestore { Task { await model.restore(entry) } }
                confirmRestore = nil
            }
            Button(L("Cancel"), role: .cancel) { confirmRestore = nil }
        } message: {
            Text(L("Puts the original pre-write artwork files back."))
        }
    }
}

struct BackupRow: View {
    let entry: BackupEntry
    let onRestore: () -> Void
    let onDelete: () -> Void
    @State private var artwork: UIImage?
    @State private var showingPreview = false

    var body: some View {
        HStack(spacing: 12) {
            Button {
                showingPreview = true
            } label: {
                if let artwork {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 62, height: 42)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                } else {
                    Image(systemName: "photo")
                        .frame(width: 62, height: 42)
                }
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(L("Preview"))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.cardName).lineLimit(1)
                Text("\(dateString(entry.createdAt)) · " + String(format: L("%d files"), entry.fileCount))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(L("Restore"), action: onRestore)
                .font(.footnote.weight(.medium))
                .buttonStyle(.borderless)
        }
        .task(id: entry.id) {
            let selected = entry
            let preview = await Task.detached(priority: .utility) { () -> UIImage? in
                guard let bytes = CardStore.shared.backupArtwork(selected),
                      let image = Skins.image(fromArt: bytes),
                      let data = Skins.thumbnail(fromImage: image, maxDimension: 800) else {
                    return nil
                }
                return UIImage(data: data)
            }.value
            if !Task.isCancelled {
                artwork = preview
            }
        }
        .sheet(isPresented: $showingPreview) {
            NavigationStack {
                VStack(spacing: 18) {
                    Text(entry.cardName).font(.headline)
                    Text(entry.createdAt.formatted()).foregroundStyle(.secondary)
                    if let artwork {
                        Image(uiImage: artwork).resizable().scaledToFit()
                    } else {
                        Label(L("Preview unavailable"), systemImage: "photo")
                    }
                }
                .padding()
                .navigationTitle(L("Preview"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button(L("Done")) {
                        showingPreview = false
                    }
                }
            }
        }
        .swipeActions {
            Button(role: .destructive, action: onDelete) {
                Label(L("Delete"), systemImage: "trash")
            }
        }
    }

    private func dateString(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: date)
    }
}
