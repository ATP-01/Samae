// SPDX-License-Identifier: GPL-3.0-only
//
//  CleanerView.swift
//  Cleaner tools: per-app caches and the system Logs folder.
//

import SwiftUI

private func formatBytes(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

struct CleanerView: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @StateObject private var model = CleanerModel()

    var body: some View {
        List {
            Section {
                NavigationLink {
                    AppCachesView(model: model)
                } label: {
                    ToolRow(icon: "app.badge", tint: .teal,
                            title: L("App Caches"),
                            detail: L("Free cached data per app"))
                }
            }
            .themedCard()

            Section {
                HStack {
                    Label(L("Logs"), systemImage: "doc.text.magnifyingglass")
                    Spacer()
                    Text(model.logsSizeText)
                        .foregroundStyle(.secondary).monospacedDigit()
                }
                Button {
                    model.scanLogs()
                } label: {
                    Label(L("Scan Logs"), systemImage: "arrow.clockwise")
                }
                .disabled(model.busy)
                Button(role: .destructive) {
                    model.cleanLogs()
                } label: {
                    Label(L("Clean Logs"), systemImage: "trash")
                }
                .disabled(model.busy)
            } header: {
                Text(L("Logs"))
            } footer: {
                Text(L("Clears /var/mobile/Library/Logs (crash, diagnostic and system logs). Safe to remove."))
            }
            .themedCard()
        }
        .navigationTitle(L("Cleaner"))
        .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
        .overlay {
            if model.busy {
                Group {
                    if model.hasProgress {
                        VStack(spacing: 10) {
                            ProgressView(value: model.progress).progressViewStyle(.linear).frame(width: 200)
                            Text(model.busyText).font(.footnote).monospacedDigit()
                        }
                    } else {
                        ProgressView(model.busyText)
                    }
                }
                .padding(20).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task { if model.logsSize < 0 { model.scanLogs() } }
        .alert(Brand.name, isPresented: Binding(
            get: { model.message != nil }, set: { if !$0 { model.message = nil } }
        )) { Button(L("OK")) { model.message = nil } } message: { Text(model.message ?? "") }
    }
}

private struct AppCachesView: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @ObservedObject var model: CleanerModel

    var body: some View {
        List {
            if model.caches.isEmpty && !model.busy {
                Section { Text(L("No app caches found. Tap Scan.")).foregroundStyle(.secondary) }
                .themedCard()
            }
            if !model.caches.isEmpty {
                Section {
                    Button(role: .destructive) {
                        model.cleanAllCaches()
                    } label: {
                        Label(String(format: L("Clean all (%@)"), formatBytes(model.totalCacheBytes)),
                              systemImage: "trash")
                    }
                    .disabled(model.busy)
                }
                .themedCard()
                ForEach(CacheKind.allCases, id: \.self) { kind in
                    let kindItems = model.caches.filter { $0.kind == kind }
                    if !kindItems.isEmpty {
                        Section {
                            ForEach(kindItems) { item in
                                HStack {
                                    AppIconView(bundleID: item.bundleID, name: item.displayName)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.displayName)
                                        Text(verbatim: item.bundleID)
                                            .font(.caption2.monospaced()).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Text(formatBytes(item.bytes))
                                        .foregroundStyle(.secondary).monospacedDigit()
                                    Button {
                                        model.cleanCache(item)
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                    .buttonStyle(.borderless).tint(.red)
                                    .disabled(model.busy)
                                }
                            }
                        } header: {
                            Text("\(kind.title) · \(kindItems.count)")
                        }
                        .themedCard()
                    }
                }
            }
        }
        .navigationTitle(L("App Caches"))
        .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Scan")) { model.scanCaches() }.disabled(model.busy)
            }
        }
        .overlay {
            if model.busy {
                Group {
                    if model.hasProgress {
                        VStack(spacing: 10) {
                            ProgressView(value: model.progress).progressViewStyle(.linear).frame(width: 200)
                            Text(model.busyText).font(.footnote).monospacedDigit()
                        }
                    } else {
                        ProgressView(model.busyText)
                    }
                }
                .padding(20).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task { if model.caches.isEmpty { model.scanCaches() } }
    }
}

@MainActor
final class CleanerModel: ObservableObject {
    @Published var caches: [AppCacheItem] = []
    @Published var logsSize: Int64 = -1
    @Published var busy = false
    @Published var busyText = ""
    @Published var progress: Double = 0
    @Published var hasProgress = false
    @Published var message: String?

    var totalCacheBytes: Int64 { caches.reduce(0) { $0 + $1.bytes } }
    var logsSizeText: String {
        logsSize < 0 ? "—" : ByteCountFormatter.string(fromByteCount: logsSize, countStyle: .file)
    }

    func scanCaches() {
        guard !busy else { return }
        busy = true; busyText = L("Scanning…"); progress = 0; hasProgress = true
        Task {
            let items = await Task.detached(priority: .userInitiated) { [weak self] in
                CleanerStore.scanAppCaches(progress: { done, total in
                    guard total > 0 else { return }
                    let step = max(1, total / 100)
                    guard done == total || done % step == 0 else { return }
                    let frac = Double(done) / Double(total)
                    Task { @MainActor in
                        self?.progress = frac
                        self?.busyText = String(format: L("Scanning… %d of %d"), done, total)
                    }
                })
            }.value
            caches = items; busy = false; hasProgress = false
        }
    }

    func cleanCache(_ item: AppCacheItem) {
        guard !busy else { return }
        busy = true; busyText = L("Cleaning…")
        Task {
            let freed = await Task.detached(priority: .userInitiated) { CleanerStore.cleanAppCache(item) }.value
            caches.removeAll { $0.id == item.id }
            busy = false
            message = String(format: L("Freed %@."), ByteCountFormatter.string(fromByteCount: freed, countStyle: .file))
        }
    }

    func cleanAllCaches() {
        guard !busy else { return }
        let items = caches
        busy = true; busyText = L("Cleaning…")
        Task {
            let freed = await Task.detached(priority: .userInitiated) {
                items.reduce(Int64(0)) { $0 + CleanerStore.cleanAppCache($1) }
            }.value
            caches = []; busy = false
            message = String(format: L("Freed %@."), ByteCountFormatter.string(fromByteCount: freed, countStyle: .file))
        }
    }

    func scanLogs() {
        guard !busy else { return }
        busy = true; busyText = L("Scanning…")
        Task {
            let size = await Task.detached(priority: .userInitiated) { CleanerStore.logsSize() }.value
            logsSize = size; busy = false
        }
    }

    func cleanLogs() {
        guard !busy else { return }
        busy = true; busyText = L("Cleaning…")
        Task {
            let freed = await Task.detached(priority: .userInitiated) { CleanerStore.cleanLogs() }.value
            logsSize = 0; busy = false
            message = String(format: L("Freed %@."), ByteCountFormatter.string(fromByteCount: freed, countStyle: .file))
        }
    }
}
