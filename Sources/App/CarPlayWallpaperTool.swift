// SPDX-License-Identifier: GPL-3.0-only
//
//  CarPlayWallpaperTool.swift
//  Replace the CarPlay wallpapers by overwriting their .cpbitmap cache files.
//

import SwiftUI
import PhotosUI

struct CarPlayWallpaperTool: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @EnvironmentObject private var app: AppModel
    @AppStorage("Samae.carplay.channelOrder") private var channelOrderRaw = CPBitmapTemplate.ChannelOrder.bgra.rawValue
    @AppStorage("Samae.carplay.seenGuide") private var seenGuide = false

    @State private var items: [CarPlayWallpaperItem] = []
    @State private var previews: [String: UIImage] = [:]
    @State private var loading = true
    @State private var busy = false
    @State private var loadError: String?
    @State private var pickingFor: CarPlayWallpaperItem?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showPicker = false
    @State private var showGuide = false
    @State private var alert: AlertKind?

    private enum AlertKind: Identifiable {
        case done(String), error(String)
        var id: String { switch self { case .done(let m): return "d"+m; case .error(let m): return "e"+m } }
    }
    private var order: CPBitmapTemplate.ChannelOrder {
        CPBitmapTemplate.ChannelOrder(rawValue: channelOrderRaw) ?? .bgra
    }

    var body: some View {
        List {
            Section {
                Button { showGuide = true } label: {
                    Label(L("Quick Start"), systemImage: "sparkles")
                }
            } footer: {
                Text(L("Pick a photo for a wallpaper slot, then Apply. Your image is rendered into the slot's exact size. Reconnect CarPlay to see it."))
            }
            .themedCard()

            if loading {
                Section { HStack { ProgressView(); Text(L("Loading…")) } }
                .themedCard()
            } else if let loadError {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "car").font(.largeTitle).foregroundStyle(.secondary)
                        Text(loadError).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button(L("Try Again")) { Task { await load() } }.buttonStyle(.borderedProminent)
                    }.frame(maxWidth: .infinity).padding(.vertical, 8)
                }
                .themedCard()
            } else if items.isEmpty {
                Section { Text(L("No CarPlay wallpaper cache was found yet. Connect to CarPlay once so it generates the wallpapers.")).foregroundStyle(.secondary) }
                .themedCard()
            } else {
                Section {
                    ForEach(items) { item in row(item) }
                } header: {
                    Text(L("Wallpaper slots"))
                } footer: {
                    Text(L("Dark and Light are the two CarPlay appearances. Each slot keeps a backup you can restore."))
                }
                .themedCard()
            }

            Section {
                Picker(L("Channel order"), selection: $channelOrderRaw) {
                    ForEach(CPBitmapTemplate.ChannelOrder.allCases) { o in
                        Text(o.label).tag(o.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text(L("Settings"))
            } footer: {
                Text(L("If the applied wallpaper's colors look swapped (red/blue), switch the channel order and apply again."))
            }
            .themedCard()
        }
        .navigationTitle(L("CarPlay Wallpaper"))
        .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
        .overlay { if busy { ProgressView().padding(20).background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12)) } }
        .task { await load(); if !seenGuide { showGuide = true } }
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem, let target = pickingFor else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self) {
                    await apply(data, to: target)
                }
                pickerItem = nil; pickingFor = nil
            }
        }
        .sheet(isPresented: $showGuide) { guideSheet }
        .alert(item: $alert) { kind in
            switch kind {
            case .done(let m): return Alert(title: Text(Brand.name), message: Text(m), dismissButton: .default(Text(L("OK"))))
            case .error(let m): return Alert(title: Text(Brand.name), message: Text(m), dismissButton: .default(Text(L("OK"))))
            }
        }
    }

    @ViewBuilder private func row(_ item: CarPlayWallpaperItem) -> some View {
        HStack(spacing: 12) {
            Group {
                if let img = previews[item.fileName] {
                    Image(uiImage: img).resizable().scaledToFill()
                } else {
                    Image(systemName: "photo").foregroundStyle(.secondary)
                }
            }
            .frame(width: 54, height: 36).clipShape(RoundedRectangle(cornerRadius: 6))
            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.appearance == .dark ? L("Dark") : (item.appearance == .light ? L("Light") : item.fileName))
                Text(verbatim: item.fileName).font(.caption2.monospaced()).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if CarPlayWallpaperStore.hasBackup(item.fileName) {
                Button { Task { await restore(item) } } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.borderless).tint(.orange).disabled(busy)
            }
            Button(L("Pick")) { pickingFor = item; showPicker = true }
                .buttonStyle(.bordered).disabled(busy)
        }
    }

    private var guideSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    guideStep("car.fill", L("Connect to CarPlay once"), L("Plug into your car (or wireless CarPlay) so iOS generates the wallpaper cache. Then come back here."))
                    guideStep("photo.on.rectangle", L("Pick your images"), L("Tap Pick next to the Dark and/or Light slot and choose a photo. It's cropped to fill the slot's exact size."))
                    guideStep("checkmark.seal", L("Apply"), L("Your photo overwrites that wallpaper's cache file. The original is backed up so you can restore it any time."))
                    guideStep("arrow.clockwise", L("Reconnect CarPlay"), L("Disconnect and reconnect CarPlay (or restart the head unit) to see the new wallpaper."))
                }.padding(20)
            }
            .navigationTitle(L("Quick Start"))
            .navigationBarTitleDisplayMode(.inline)
            .themedScreenBackground(themeID)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(L("Done")) { seenGuide = true; showGuide = false } } }
        }
    }

    @ViewBuilder private func guideStep(_ icon: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.body.weight(.semibold)).foregroundStyle(.tint)
                .frame(width: 34, height: 34).background(.tint.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(body).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func load() async {
        loading = true; loadError = nil
        let result: Result<[CarPlayWallpaperItem], Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try CarPlayWallpaperStore.list { SamaeLog.shared.append("[carplay] \($0)") }) }
            catch { return .failure(error) }
        }.value
        loading = false
        switch result {
        case .success(let list):
            items = list
            for item in list {
                let img = await Task.detached(priority: .utility, operation: { CarPlayWallpaperStore.preview(of: item) }).value
                if let img { previews[item.fileName] = img }
            }
        case .failure(let error):
            items = []; loadError = error.localizedDescription
        }
    }

    private func apply(_ data: Data, to item: CarPlayWallpaperItem) async {
        guard !busy else { return }
        busy = true
        let ord = order
        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do { try CarPlayWallpaperStore.apply(imageData: data, to: item, order: ord) { SamaeLog.shared.append("[carplay] \($0)") }; return .success(()) }
            catch { return .failure(error) }
        }.value
        busy = false
        switch result {
        case .success:
            if let img = await Task.detached(priority: .utility, operation: { CarPlayWallpaperStore.preview(of: item) }).value {
                previews[item.fileName] = img
            }
            alert = .done(L("Applied. Reconnect CarPlay to see the new wallpaper."))
        case .failure(let error):
            alert = .error(error.localizedDescription)
        }
    }

    private func restore(_ item: CarPlayWallpaperItem) async {
        guard !busy else { return }
        busy = true
        let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
            do { try CarPlayWallpaperStore.restore(item) { SamaeLog.shared.append("[carplay] \($0)") }; return .success(()) }
            catch { return .failure(error) }
        }.value
        busy = false
        if case .failure(let error) = result { alert = .error(error.localizedDescription); return }
        if let img = await Task.detached(priority: .utility, operation: { CarPlayWallpaperStore.preview(of: item) }).value {
            previews[item.fileName] = img
        }
        alert = .done(L("Restored. Reconnect CarPlay to see the original."))
    }
}
