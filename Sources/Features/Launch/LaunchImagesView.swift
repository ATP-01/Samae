// SPDX-License-Identifier: GPL-3.0-only
//
//  LaunchImagesView.swift
//  Lists every installed user app, then shows its launch snapshots and lets
//  the user replace one with a photo from their library.
//

import SwiftUI
import PhotosUI

struct LaunchImagesView: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @State private var apps: [LaunchImageApp] = []
    @State private var query = ""
    @State private var loading = true
    @State private var errorMessage: String?

    private var filtered: [LaunchImageApp] {
        guard !query.isEmpty else { return apps }
        return apps.filter { $0.name.localizedCaseInsensitiveContains(query)
                          || $0.bundleID.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            if loading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(L("Reading installed apps…"))
                }
                .themedCard()
            } else if apps.isEmpty {
                Text(L("No user apps found."))
                    .foregroundStyle(.secondary)
                    .themedCard()
            } else {
                Section {
                    ForEach(filtered) { app in
                        NavigationLink {
                            LaunchImagesDetailView(app: app)
                        } label: {
                            HStack(spacing: 12) {
                                AppIconView(bundleID: app.bundleID, name: app.name)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(app.name).font(.body)
                                    Text(app.bundleID).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .themedCard()
                    }
                } header: {
                    Text(String(format: L("%d apps"), filtered.count))
                } footer: {
                    Text(L("Replace an app's launch snapshot with any photo. Samae keeps the original so you can restore it later."))
                }
            }

            if let errorMessage {
                Section { Text(errorMessage).foregroundStyle(.red).themedCard() }
            }
        }
        .navigationTitle(L("App Launch Images"))
        .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
        .toolbarBackground(.visible, for: .navigationBar)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: L("Search apps"))
        .task { await reload() }
        .refreshable { await reload() }
    }

    private func reload() async {
        loading = true
        defer { loading = false }
        let list = await Task.detached(priority: .userInitiated) {
            LaunchImagesStore.applications()
        }.value
        apps = list
    }
}

// MARK: - Detail

struct LaunchImagesDetailView: View {
    let app: LaunchImageApp
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @State private var slots: [LaunchImageSlot] = []
    @State private var loading = true
    @State private var loadError: String?
    @State private var pickerItem: PhotosPickerItem?
    @State private var busySlot: String?
    @State private var toast: String?
    @State private var selectedSlot: LaunchImageSlot?
    @State private var showPhotoPicker = false
    @State private var confirmDeleteAll = false

    var body: some View {
        List {
            if loading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(L("Scanning launch snapshots…"))
                }
                .themedCard()
            } else if slots.isEmpty {
                Section {
                    Text(L("No launch snapshots found. Open the app once, then come back here."))
                        .foregroundStyle(.secondary)
                        .themedCard()
                }
            } else {
                Section {
                    ForEach(slots) { slot in
                        slotRow(slot)
                            .themedCard()
                    }
                } header: {
                    Text(L("Snapshots"))
                } footer: {
                    Text(L("Tap a snapshot to replace it with a photo. Swipe left on a snapshot to delete or restore it. The original is kept."))
                }

                Section {
                    Button(role: .destructive) {
                        confirmDeleteAll = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "trash.fill")
                                .font(.system(size: 16, weight: .semibold))
                            Text(L("Delete all snapshots"))
                                .font(.body.weight(.semibold))
                        }
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(
                            ZStack {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(.ultraThinMaterial)
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(Color.red.opacity(0.14))
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(
                                        LinearGradient(colors: [.white.opacity(0.35), .red.opacity(0.28)],
                                                       startPoint: .top, endPoint: .bottom),
                                        lineWidth: 1)
                            }
                        )
                        .shadow(color: .red.opacity(0.18), radius: 10, y: 4)
                    }
                    .buttonStyle(.plain)
                    .disabled(busySlot != nil)
                    .opacity(busySlot != nil ? 0.5 : 1)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowBackground(Color.clear)
                } footer: {
                    Text(L("Deletes this app's launch snapshot files. iOS recreates them the next time you open the app."))
                }
            }

            if let loadError {
                Section { Text(loadError).foregroundStyle(.red).themedCard() }
            }
        }
        .navigationTitle(app.name)
        .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
        .task { await reload() }
        .refreshable { await reload() }
        .photosPicker(isPresented: $showPhotoPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, item in
            guard let item, let slot = selectedSlot else { return }
            Task { await apply(item: item, to: slot) }
        }
        .alert(L("Delete all snapshots"), isPresented: $confirmDeleteAll) {
            Button(L("Cancel"), role: .cancel) { }
            Button(L("Delete"), role: .destructive) { Task { await deleteAllSnapshots() } }
        } message: {
            Text(L("Deletes this app's launch snapshot files. iOS recreates them the next time you open the app."))
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.footnote)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .padding(.bottom, 20)
                    .transition(.opacity)
            }
        }
    }

    @ViewBuilder private func slotRow(_ slot: LaunchImageSlot) -> some View {
        HStack(spacing: 12) {
            if let img = LaunchImagesStore.previewImage(for: slot) {
                Image(uiImage: img)
                    .resizable().scaledToFill()
                    .frame(width: 56, height: 56)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(.quaternary)
                    .frame(width: 56, height: 56)
                    .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(slot.fileName).font(.footnote).lineLimit(1).truncationMode(.middle)
                Text("\(slot.width)×\(slot.height) • \(sizeString(slot.bytes))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if busySlot == slot.id {
                ProgressView()
            } else {
                Button {
                    selectedSlot = slot
                    showPhotoPicker = true
                } label: {
                    Label(L("Replace"), systemImage: "photo.on.rectangle")
                        .labelStyle(.iconOnly)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 46, height: 36)
                        .background(
                            ZStack {
                                Capsule(style: .continuous).fill(.ultraThinMaterial)
                                Capsule(style: .continuous).fill(Color.accentColor.opacity(0.18))
                                Capsule(style: .continuous).strokeBorder(
                                    LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0.06)],
                                                   startPoint: .top, endPoint: .bottom),
                                    lineWidth: 0.8)
                            }
                        )
                        .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(L("Replace"))
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            guard busySlot != slot.id else { return }
            selectedSlot = slot
            showPhotoPicker = true
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                Task { await deleteSnapshot(slot) }
            } label: { Label(L("Delete"), systemImage: "trash") }
            if LaunchImagesStore.hasBackup(for: slot, in: app) {
                Button {
                    Task { await restore(slot) }
                } label: { Label(L("Restore"), systemImage: "arrow.uturn.backward") }
                .tint(.blue)
            }
        }
    }

    private func reload() async {
        loading = true
        defer { loading = false }
        do {
            let found = try await Task.detached(priority: .userInitiated) {
                try LaunchImagesStore.slots(for: app)
            }.value
            slots = found
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func apply(item: PhotosPickerItem, to slot: LaunchImageSlot) async {
        pickerItem = nil
        selectedSlot = nil
        showPhotoPicker = false
        busySlot = slot.id
        defer { busySlot = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                SamaeLog.shared.append("[launch] picker returned no usable image data")
                showToast(L("Could not read that photo."))
                return
            }
            SamaeLog.shared.append("[launch] picked \(data.count) bytes → \(slot.fileName) \(slot.width)x\(slot.height)")
            try await Task.detached(priority: .userInitiated) {
                try LaunchImagesStore.apply(image, to: slot, in: app)
            }.value
            showToast(L("Replaced."))
            await reload()
        } catch {
            SamaeLog.shared.append("[launch] apply error: \(error.localizedDescription)")
            showToast(error.localizedDescription)
        }
    }

    private func deleteSnapshot(_ slot: LaunchImageSlot) async {
        busySlot = slot.id
        defer { busySlot = nil }
        do {
            try await Task.detached(priority: .userInitiated) {
                try LaunchImagesStore.delete(slot, in: app)
            }.value
            showToast(L("Deleted."))
            await reload()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func deleteAllSnapshots() async {
        busySlot = "all"
        defer { busySlot = nil }
        do {
            let n = try await Task.detached(priority: .userInitiated) {
                try LaunchImagesStore.deleteAll(for: app)
            }.value
            showToast(String(format: L("Deleted %d snapshots."), n))
            await reload()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func restore(_ slot: LaunchImageSlot) async {
        busySlot = slot.id
        defer { busySlot = nil }
        do {
            try await Task.detached(priority: .userInitiated) {
                try LaunchImagesStore.restore(slot, in: app)
            }.value
            showToast(L("Restored."))
            await reload()
        } catch {
            showToast(error.localizedDescription)
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.2)) { toast = text }
        Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            withAnimation(.easeIn(duration: 0.2)) { toast = nil }
        }
    }

    private func sizeString(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
