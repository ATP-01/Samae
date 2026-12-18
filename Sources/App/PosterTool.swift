// SPDX-License-Identifier: GPL-3.0-only
//
//  PosterTool.swift
//  PosterBoard wallpaper tool: browse the online catalogue or import .tendies
//  packs, review what is ready, then apply through the access transport.
//

import SwiftUI
import UniformTypeIdentifiers
import UIKit
import PhotosUI

@MainActor
struct PosterTool: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @StateObject private var imports = PosterImports()
    @State private var busy = false
    @State private var showImporter = false
    @State private var showBrowser = false
    @State private var confirmClear = false
    @State private var confirmResetInstalled = false
    @State private var installed: [PosterStore.InstalledWallpaper] = []
    @State private var videoItem: PhotosPickerItem?
    @State private var videoReverses = false
    @State private var feedback: Feedback?

    private struct Feedback: Identifiable {
        let id = UUID()
        let message: String
        let offersOpen: Bool
    }

    var body: some View {
        List {
            // 1 · Get wallpapers
            Section {
                Button { showBrowser = true } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L("Browse Wallpapers")).foregroundStyle(.primary)
                            Text(L("Animated previews, sorted by category and awards"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "sparkles.rectangle.stack.fill").foregroundStyle(.tint)
                    }
                }
                Button { showImporter = true } label: {
                    Label(L("Import .tendies"), systemImage: "square.and.arrow.down")
                }
            } header: {
                Label(L("Get Wallpapers"), systemImage: "photo.on.rectangle.angled")
            }
            .themedCard()

            // 2 · Review
            Section {
                if imports.files.isEmpty {
                    Text(L("Nothing added yet. Browse or import a wallpaper to get started."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(imports.files, id: \.self) { url in
                        Label {
                            Text(url.deletingPathExtension().lastPathComponent).lineLimit(1)
                        } icon: {
                            Image(systemName: "doc.richtext").foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { imports.remove(at: $0) }
                    Button(role: .destructive) { confirmClear = true } label: {
                        Label(L("Remove All"), systemImage: "trash")
                    }
                }
            } header: {
                HStack {
                    Label(L("Ready to Apply"), systemImage: "tray.full")
                    Spacer()
                    if !imports.files.isEmpty { Text(verbatim: "\(imports.files.count)") }
                }
            } footer: {
                if imports.files.count > 5 {
                    Label(L("More than 5 packs at once is not recommended \u{2014} apply in smaller batches."),
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                } else {
                    Text(L("Import up to about 5 wallpaper packs at a time. Importing many at once is not recommended."))
                }
            }
            .themedCard()

            // 2b · Import video
            Section {
                Toggle(L("Loop back and forth"), isOn: $videoReverses)
                PhotosPicker(selection: $videoItem, matching: .videos, photoLibrary: .shared()) {
                    Label(L("Import a video"), systemImage: "film")
                }
                .disabled(busy)
            } header: {
                Text(L("Video wallpaper"))
            } footer: {
                Text(L("Turns a short video (up to 12 seconds) into a PosterBoard wallpaper. The template is iPad-oriented (810 × 1080); it still installs on iPhone but may be cropped."))
            }
            .themedCard()

            // 3 · Apply
            Section {
                Button { apply() } label: {
                    HStack(spacing: 8) {
                        if busy { ProgressView().tint(.white) } else { Image(systemName: "wand.and.stars") }
                        Text(L("Apply Wallpapers")).fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(busy || imports.files.isEmpty)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                Text(L("Writes the imported wallpaper packs into PosterBoard. Open PosterBoard afterwards and close it from the App Switcher to apply."))
                    .padding(.top, 6)
            }
            .themedCard()

            // 4 · Installed on device
            if !installed.isEmpty {
                Section {
                    ForEach(installed) { item in
                        HStack {
                            Image(systemName: "photo.on.rectangle.angled").foregroundStyle(.secondary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).lineLimit(1)
                                Text(item.date, style: .date).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { removeInstalled(at: $0) }

                    Button(role: .destructive) { confirmResetInstalled = true } label: {
                        Label(L("Remove all wallpapers"), systemImage: "trash")
                    }
                    .disabled(busy)
                } header: {
                    Text(L("Installed wallpapers"))
                } footer: {
                    Text(L("Swipe a wallpaper to delete just that one, or remove all at once. Open PosterBoard and close it from the App Switcher afterwards."))
                }
                .themedCard()
            }
        }
        .navigationTitle(Text(verbatim: "PosterBoard"))
        .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
        .disabled(busy)
        .overlay { if busy { busyOverlay } }
        .onAppear { imports.reload(); installed = PosterStore.installedWallpapers() }
        .onChange(of: videoItem) { _, item in handleVideo(item) }
        .sheet(isPresented: $showBrowser, onDismiss: { imports.reload() }) {
            TendiesBrowser(imports: imports)
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.data],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result {
                urls.forEach { imports.append($0) }
            }
        }
        .background(
            Color.clear.alert(L("Remove all added wallpapers?"), isPresented: $confirmClear) {
                Button(L("Remove All"), role: .destructive) { imports.clear() }
                Button(L("Cancel"), role: .cancel) {}
            }
        )
        .background(
            Color.clear.alert(L("Remove installed wallpapers?"), isPresented: $confirmResetInstalled) {
                Button(L("Remove"), role: .destructive) { resetInstalled() }
                Button(L("Cancel"), role: .cancel) {}
            } message: {
                Text(L("This clears the wallpaper descriptors on the device. Open PosterBoard afterwards and close it from the App Switcher to finish."))
            }
        )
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

    private func resetInstalled() {
        guard !busy else { return }
        busy = true
        Task.detached(priority: .userInitiated) {
            let result: Result<Void, Error> = {
                do { try PosterStore.reset { SamaeLog.shared.append("[poster] \($0)") }; return .success(()) }
                catch { return .failure(error) }
            }()
            await MainActor.run {
                busy = false
                switch result {
                case .success:
                    installed = PosterStore.installedWallpapers()
                    feedback = Feedback(message: L("Removed installed wallpapers. Open PosterBoard, then close it from the App Switcher to finish."), offersOpen: true)
                case .failure(let error):
                    feedback = Feedback(message: error.localizedDescription, offersOpen: false)
                }
            }
        }
    }

    /// Deletes one installed wallpaper (swipe-to-delete in the list).
    private func removeInstalled(at offsets: IndexSet) {
        let items = offsets.map { installed[$0] }
        installed.remove(atOffsets: offsets)   // optimistic UI update
        Task.detached(priority: .userInitiated) {
            for item in items {
                try? PosterStore.remove(item) { SamaeLog.shared.append("[poster] \($0)") }
            }
            let fresh = PosterStore.installedWallpapers()
            await MainActor.run { installed = fresh }
        }
    }

    private func handleVideo(_ item: PhotosPickerItem?) {
        guard let item, !busy else { return }
        busy = true
        let reverses = videoReverses
        Task {
            let movie: Movie? = try? await item.loadTransferable(type: Movie.self)
            guard let movie else {
                busy = false; videoItem = nil
                feedback = Feedback(message: L("Could not load that video."), offersOpen: false)
                return
            }
            let result: Result<String, Error> = await Task.detached(priority: .userInitiated) {
                do { return .success(try await VideoWallpaperStore.importVideo(from: movie.url, autoReverses: reverses) { SamaeLog.shared.append("[video] \($0)") }) }
                catch { return .failure(error) }
            }.value
            busy = false
            videoItem = nil
            switch result {
            case .success:
                installed = PosterStore.installedWallpapers()
                feedback = Feedback(message: L("Video wallpaper added. Open PosterBoard, then close it from the App Switcher to finish."), offersOpen: true)
            case .failure(let error):
                feedback = Feedback(message: error.localizedDescription, offersOpen: false)
            }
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
                    installed = PosterStore.installedWallpapers()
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
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @ObservedObject var imports: PosterImports
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm = TendiesVM()
    @AppStorage("Samae.wallpaperCategory") private var categoryRaw = WallpaperCategory.all.rawValue
    @AppStorage("Samae.wallpaperSort") private var sortRaw = WallpaperSort.featured.rawValue
    @AppStorage("Samae.animateWallpaperPreviews") private var animatePreviews = true
    @State private var importError: String?
    @State private var showSource = false
    @State private var sourceDraft = ""

    private var category: WallpaperCategory { WallpaperCategory(rawValue: categoryRaw) ?? .all }
    private var sort: WallpaperSort { WallpaperSort(rawValue: sortRaw) ?? .featured }
    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 230), spacing: 14)]

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(L("Wallpapers"))
                .navigationBarTitleDisplayMode(.inline)
                .themedScreenBackground(themeID)
                .searchable(text: $vm.query,
                            placement: .navigationBarDrawer(displayMode: .always),
                            prompt: Text(L("Search wallpapers")))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L("Done")) { dismiss() }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Toggle(isOn: $animatePreviews) {
                                Label(L("Animate previews"), systemImage: "play.rectangle")
                            }
                            Button { Task { await vm.load() } } label: {
                                Label(L("Reload"), systemImage: "arrow.clockwise")
                            }
                            .disabled(vm.loading)
                            Button {
                                sourceDraft = vm.repoURL
                                showSource = true
                            } label: {
                                Label(L("Wallpaper Source\u{2026}"), systemImage: "link")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    if !imports.files.isEmpty { readyBar }
                }
                .task { if vm.wallpapers.isEmpty { await vm.load() } }
        }
        .alert(L("Import Failed"), isPresented: Binding(
            get: { importError != nil }, set: { if !$0 { importError = nil } }
        )) {
            Button(L("OK"), role: .cancel) {}
        } message: { Text(importError ?? "") }
        .background(
            Color.clear.alert(L("Wallpaper Source"), isPresented: $showSource) {
                TextField(L("Repository JSON URL"), text: $sourceDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(L("Load")) {
                    vm.repoURL = sourceDraft
                    Task { await vm.load() }
                }
                Button(L("Use default repo")) {
                    vm.useDefaultRepo()
                    Task { await vm.load() }
                }
                Button(L("Cancel"), role: .cancel) {}
            } message: {
                Text(L("Paste a JSON feed in the Nugget-Wallpapers format, or use the built-in repo."))
            }
        )
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if vm.loading && vm.wallpapers.isEmpty {
            ProgressView(L("Loading wallpapers…"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = vm.errorMessage, vm.wallpapers.isEmpty {
            errorView(error)
        } else {
            let sections = vm.sections(category: category, sort: sort)
            let total = sections.reduce(0) { $0 + $1.items.count }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker(L("Category"), selection: $categoryRaw) {
                        ForEach(WallpaperCategory.allCases) { c in
                            Text(verbatim: "\(c.title) (\(vm.count(c)))").tag(c.rawValue)
                        }
                    }
                    .pickerStyle(.segmented)

                    HStack {
                        Text(String(format: L("%d wallpapers"), total))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Menu {
                            Picker(L("Sort"), selection: $sortRaw) {
                                ForEach(WallpaperSort.allCases) { s in
                                    Label(s.title, systemImage: s.systemImage).tag(s.rawValue)
                                }
                            }
                        } label: {
                            Label(sort.title, systemImage: "arrow.up.arrow.down")
                                .font(.footnote.weight(.semibold))
                        }
                    }

                    if sections.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").font(.title).foregroundStyle(.secondary)
                            Text(L("No results")).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                    } else {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 18) {
                            ForEach(sections) { section in
                                Section {
                                    ForEach(section.items) { card($0) }
                                } header: {
                                    if let title = section.title {
                                        sectionHeader(title, count: section.items.count)
                                    }
                                }
                                .themedCard()
                            }
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 8)
            }
            .refreshable { await vm.load() }
            .scrollDismissesKeyboard(.immediately)
        }
    }

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).font(.title3.weight(.bold))
            Text(verbatim: "\(count)").font(.subheadline).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.top, 6)
    }

    // MARK: Card

    private func card(_ wallpaper: Tendies) -> some View {
        let added = imports.fileNames.contains(wallpaper.localFileName)
        let busy = vm.downloading.contains(wallpaper.id)
        return Button {
            Task { await toggle(wallpaper, added: added) }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Color(.tertiarySystemFill)
                    .aspectRatio(320.0 / 693.0, contentMode: .fit)
                    .overlay { AnimatedImageView(url: wallpaper.previewURL, animate: animatePreviews) }
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(added ? Color.accentColor : Color.primary.opacity(0.08),
                                          lineWidth: added ? 3 : 1)
                    }
                    .overlay(alignment: .topLeading) {
                        if wallpaper.isContestEntry, let contest = wallpaper.contest {
                            Text(contest)
                                .font(.caption2.weight(.bold))
                                .lineLimit(1)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.ultraThinMaterial, in: Capsule())
                                .padding(8)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        statusBadge(added: added, busy: busy).padding(8)
                    }
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 4)

                VStack(alignment: .leading, spacing: 2) {
                    Text(wallpaper.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle(for: wallpaper))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .contextMenu {
            if added {
                Button(role: .destructive) { imports.remove(named: wallpaper.localFileName) } label: {
                    Label(L("Remove from Ready to Apply"), systemImage: "minus.circle")
                }
            } else {
                Button { Task { await add(wallpaper) } } label: {
                    Label(L("Add to Ready to Apply"), systemImage: "plus.circle")
                }
            }
            if let description = wallpaper.description, !description.isEmpty {
                Text(description)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(added ? .isSelected : [])
    }

    private func subtitle(for wallpaper: Tendies) -> String {
        if let authors = wallpaper.authors, !authors.isEmpty { return authors }
        if let description = wallpaper.description, !description.isEmpty { return description }
        return wallpaper.source == WallpaperSource.apple ? L("Apple") : L("Community")
    }

    private func statusBadge(added: Bool, busy: Bool) -> some View {
        ZStack {
            if busy {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: added ? "checkmark" : "arrow.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(added ? Color.white : Color.primary)
            }
        }
        .frame(width: 30, height: 30)
        .background {
            if added && !busy {
                Circle().fill(Color.accentColor)
            } else {
                Circle().fill(.ultraThinMaterial)
            }
        }
    }

    private var readyBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "tray.full.fill").foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(String(format: L("%d ready to apply"), imports.files.count))
                    .font(.subheadline.weight(.semibold))
                if imports.files.count > 5 {
                    Text(L("More than 5 at once is not recommended"))
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            Spacer()
            Button(L("Done")) { dismiss() }
                .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func errorView(_ error: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(L("Couldn't load wallpapers")).font(.headline)
            Text(error)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack {
                Button(L("Try Again")) { Task { await vm.load() } }
                    .buttonStyle(.borderedProminent)
                if !vm.usingDefaultRepo {
                    Button(L("Use default repo")) {
                        vm.useDefaultRepo()
                        Task { await vm.load() }
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Actions

    private func toggle(_ wallpaper: Tendies, added: Bool) async {
        if added {
            imports.remove(named: wallpaper.localFileName)
            UISelectionFeedbackGenerator().selectionChanged()
        } else {
            await add(wallpaper)
        }
    }

    private func add(_ wallpaper: Tendies) async {
        guard !vm.downloading.contains(wallpaper.id) else { return }
        vm.downloading.insert(wallpaper.id)
        defer { vm.downloading.remove(wallpaper.id) }
        do {
            _ = try await downloadTendies(wallpaper)
            imports.reload()
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } catch {
            importError = error.localizedDescription
        }
    }
}
