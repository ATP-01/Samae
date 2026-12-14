// SPDX-License-Identifier: GPL-3.0-only
//
//  PosterTool.swift
//  PosterBoard wallpaper tool: import .tendies packs, browse the online
//  catalogue, and apply them through Facet's access transport.
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit

@MainActor
struct PosterTool: View {
    @StateObject private var imports = PosterImports()
    @State private var busy = false
    @State private var showImporter = false
    @State private var showBrowser = false
    @State private var feedback: Feedback?

    private struct Feedback: Identifiable {
        let id = UUID()
        let message: String
        let offersOpen: Bool
    }

    var body: some View {
        List {
            Section {
                Button {
                    apply()
                } label: {
                    HStack {
                        if busy { ProgressView().padding(.trailing, 4) }
                        Text(L("Apply Wallpapers"))
                    }
                }
                .disabled(busy || imports.files.isEmpty)
            } footer: {
                Text(L("Writes the imported wallpaper packs into PosterBoard. Open PosterBoard afterwards and close it from the App Switcher to apply."))
                    .font(.footnote)
            }

            Section {
                Button { showImporter = true } label: {
                    Label(L("Import .tendies"), systemImage: "square.and.arrow.down")
                }
                .disabled(busy)
                Button { showBrowser = true } label: {
                    Label(L("Browse Wallpapers"), systemImage: "square.grid.2x2")
                }
                .disabled(busy)
            } footer: {
                Text(L("Import up to about 5 wallpaper packs at a time. Importing many at once is not recommended."))
                    .font(.footnote)
            }

            if !imports.files.isEmpty {
                Section {
                    ForEach(imports.files, id: \.self) { url in
                        Text(url.lastPathComponent).lineLimit(1)
                    }
                    .onDelete { imports.remove(at: $0) }
                } header: {
                    Label(L("Imported"), systemImage: "doc.on.doc")
                }
            }
        }
        .navigationTitle(Text(verbatim: "PosterBoard"))
        .navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
        .overlay { if busy { busyOverlay } }
        .sheet(isPresented: $showBrowser) {
            TendiesBrowser(imports: imports)
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.data],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                urls.forEach { imports.append($0) }
            }
        }
        .alert(Brand.name, isPresented: Binding(
            get: { feedback != nil },
            set: { if !$0 { feedback = nil } }
        ), presenting: feedback) { notice in
            if notice.offersOpen {
                Button(L("Open PosterBoard")) { Self.openPosterBoard() }
                Button(L("OK"), role: .cancel) {}
            } else {
                Button(L("OK"), role: .cancel) {}
            }
        } message: { Text($0.message) }
    }

    private var busyOverlay: some View {
        ZStack {
            Color.black.opacity(0.25).ignoresSafeArea()
            ProgressView(L("Applying…")).padding(20)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private func apply() {
        guard !busy else { return }
        busy = true
        let files = imports.files
        Task.detached(priority: .userInitiated) {
            let result: Result<PosterStore.Report, Error> = {
                do { return .success(try PosterStore.apply(at: files) { SamaeLog.shared.append("[poster] \($0)") }) }
                catch { return .failure(error) }
            }()
            await MainActor.run {
                busy = false
                switch result {
                case .success(let report):
                    feedback = Feedback(
                        message: String(format: L("Applied %d descriptor(s). Open PosterBoard, then close it from the App Switcher to finish."), report.written),
                        offersOpen: true)
                case .failure(let error):
                    feedback = Feedback(message: L("Failed: ") + error.localizedDescription, offersOpen: false)
                }
            }
        }
    }

    /// Launches PosterBoard so iOS reloads the descriptor store.
    static func openPosterBoard() {
        let cls = objc_getClass("LSApplicationWorkspace") as? NSObject
        let ws = cls?.perform(Selector(("defaultWorkspace")))?.takeUnretainedValue()
        _ = ws?.perform(Selector(("openApplicationWithBundleID:")), with: "com.apple.PosterBoard")
    }
}

// MARK: - Online catalogue

@MainActor
struct TendiesBrowser: View {
    @ObservedObject var imports: PosterImports
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = TendiesVM()
    @State private var importError: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                repoBar
                Group {
                if vm.loading && vm.wallpapers.isEmpty {
                    ProgressView(L("Loading wallpapers…"))
                } else if let error = vm.errorMessage, vm.wallpapers.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.largeTitle).foregroundStyle(.secondary)
                        Text(L("Couldn't load wallpapers")).font(.headline)
                        Text(error).font(.footnote).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button(L("Try Again")) { Task { await vm.load() } }
                            .buttonStyle(.borderedProminent)
                    }
                    .padding()
                } else {
                    grid
                }
                }
            }
            .navigationTitle(Text(verbatim: "Wallpapers"))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $vm.query, prompt: Text(L("Search wallpapers")))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await vm.load() } } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(vm.loading)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Done")) { dismiss() }
                }
            }
            .task { await vm.load() }
        }
        .alert(L("Import Failed"), isPresented: Binding(
            get: { importError != nil }, set: { if !$0 { importError = nil } }
        )) {
            Button(L("OK"), role: .cancel) {}
        } message: { Text(importError ?? "") }
    }

    private var repoBar: some View {
        VStack(spacing: 8) {
            TextField(L("Repository JSON URL"), text: $vm.repoURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.caption.monospaced())
                .textFieldStyle(.roundedBorder)
            HStack {
                Button(L("Load")) { Task { await vm.load() } }
                    .disabled(vm.loading)
                Spacer()
                Button(L("Use default repo")) {
                    vm.useDefaultRepo()
                    Task { await vm.load() }
                }
                .foregroundStyle(.secondary)
            }
            .font(.footnote)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                ForEach(vm.filtered) { wallpaper in
                    cell(wallpaper)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .overlay {
            if vm.filtered.isEmpty && !vm.loading && !vm.query.isEmpty {
                Text(L("No results")).foregroundStyle(.secondary)
            }
        }
    }

    private func cell(_ wallpaper: Tendies) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            AnimatedImageView(url: wallpaper.previewURL, contentMode: .scaleAspectFit)
                .frame(maxWidth: .infinity, minHeight: 220)
                .background(.quaternary)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            HStack {
                Text(wallpaper.name).lineLimit(1).font(.subheadline)
                Spacer(minLength: 0)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(.secondarySystemBackground)))
        .contextMenu {
            if wallpaper.downloadURL != nil {
                Button {
                    Task { await add(wallpaper) }
                } label: { Label(L("Add to Imported"), systemImage: "arrow.down.circle") }
            }
        }
        .onTapGesture { Task { await add(wallpaper) } }
    }

    private func add(_ wallpaper: Tendies) async {
        do {
            _ = try await downloadTendies(wallpaper)
            imports.reload()
        } catch {
            importError = error.localizedDescription
        }
    }
}
