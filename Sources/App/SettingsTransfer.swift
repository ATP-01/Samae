// SPDX-License-Identifier: GPL-3.0-only
// Exchange editable values only. Imported drafts never invoke the device write path.
import SwiftUI
import UniformTypeIdentifiers

private struct SettingsFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data

    init(_ settings: PortableSettings) throws {
        data = try JSONEncoder().encode(settings)
        guard data.count <= PortableSettings.byteLimit else {
            throw CocoaError(.fileReadTooLarge)
        }
    }

    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = bytes
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct SettingsTransfer: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @EnvironmentObject private var status: StatusBarModel
    @EnvironmentObject private var springboard: SpringBoardModel
    @State private var document: SettingsFile?
    @State private var exporting = false
    @State private var importing = false
    @State private var reading = false
    @State private var pending: PortableSettings?
    @State private var message: String?

    var body: some View {
        List {
            Section {
                Button {
                    exportDraft()
                } label: {
                    Label(L("Export settings"), systemImage: "square.and.arrow.up")
                }
                Button {
                    importing = true
                } label: {
                    Label(L("Import settings"), systemImage: "square.and.arrow.down")
                }
                if reading || !springboard.loaded {
                    ProgressView()
                }
            } footer: {
                Text(L("JSON includes status bar settings, presets and supported preference switches. It excludes images, certificates and system backups."))
            }
            .themedCard()
            .disabled(reading || !springboard.loaded || springboard.busy || status.busy)
            if let settings = pending {
                Section {
                    LabeledContent(L("Status bar presets"), value: "\(settings.presets.count)")
                    ForEach(StatusBarConfig.items.sorted(by: { L($0.0) < L($1.0) }), id: \.0) { title, key in
                        if settings.status[keyPath: key] {
                            Label(L(title), systemImage: "checkmark")
                        }
                    }
                    ForEach(SBCatalog.availableTweaks.sorted(by: { L($0.titleKey) < L($1.titleKey) })) { tweak in
                        if let selected = settings.preferences[tweak.key] {
                            Label(L(tweak.titleKey), systemImage: selected ? "checkmark.circle" : "minus.circle")
                        }
                    }
                    Button(L("Load settings"), role: .destructive) {
                        load(settings)
                    }
                    .disabled(springboard.busy || status.busy || reading)
                    Button(L("Cancel")) {
                        pending = nil
                    }
                } header: {
                    Text(L("Preview"))
                } footer: {
                    Text(L("This replaces drafts and saved presets. Review each tool and tap Apply before leaving the app."))
                }
                .themedCard()
            }
            if let message {
                Text(message)
            }
        }
        .navigationTitle(L("Transfer settings"))
        .themedScreenBackground(themeID)
        .task {
            await springboard.load()
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json,
                      defaultFilename: "Samae-settings") { result in
            if case .failure(let error) = result {
                message = error.localizedDescription
            }
            document = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            pending = nil
            message = nil
            reading = true
            Task {
                defer { reading = false }
                do {
                    let url = try result.get()
                    let archive = status.usesArchive
                    let allowed = Set(SBCatalog.availableTweaks.map(\.key))
                    pending = try await Task.detached(priority: .userInitiated) {
                        let access = url.startAccessingSecurityScopedResource()
                        defer {
                            if access {
                                url.stopAccessingSecurityScopedResource()
                            }
                        }
                        let handle = try FileHandle(forReadingFrom: url)
                        defer { try? handle.close() }
                        let bytes = try handle.read(upToCount: PortableSettings.byteLimit + 1) ?? Data()
                        return try PortableSettings.decode(bytes, archive: archive, allowed: allowed)
                    }.value
                } catch {
                    message = error.localizedDescription
                }
            }
        }
    }

    private func exportDraft() {
        do {
            let draft = PortableSettings(version: 1, status: status.config,
                                         presets: status.presets, preferences: springboard.state)
            let file = try SettingsFile(draft)
            _ = try PortableSettings.decode(file.data, archive: status.usesArchive,
                                            allowed: Set(SBCatalog.availableTweaks.map(\.key)))
            document = file
            exporting = true
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }

    private func load(_ settings: PortableSettings) {
        do {
            try status.replacePresets(settings.presets)
            status.config = settings.status
            springboard.state.merge(settings.preferences) { _, imported in imported }
            pending = nil
            message = L("Drafts loaded. Review Status Bar and SpringBoard Tweaks, then tap Apply in each tool.")
        } catch {
            message = error.localizedDescription
        }
    }
}
