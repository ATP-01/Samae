// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI
import UniformTypeIdentifiers
import UIKit
import PhotosUI

@MainActor
struct LockScreenTool: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @State private var design = LockScreenDesign()
    @StateObject private var themeImport = KeypadThemeImportSession(log: { message in
        SamaeLog.shared.append("[KeypadImport] \(message)")
    })
    @State private var busy = false
    @State private var showPasscodeRepo = false
    @State private var busyTitle = "Working…"
    @State private var name = ""
    @State private var items: [LockScreenLibrary.Item] = []
    @State private var selected: (id: UUID, design: LockScreenDesign)?
    @State private var feedback: OperationFeedback?
    @State private var confirmKeypadApply = false
    @State private var confirmKeypadRestore = false
    @State private var systemKeypad: KeypadThemeStore.Snapshot?
    @State private var isCheckingSystemKeypad = false
    @State private var systemKeypadCheckID = UUID()
    @State private var startedSystemKeypadCheckID: UUID?
    @State private var systemKeypadCheckError: String?
    @State private var systemKeypadMessage = ""
    @State private var artworkName = ""
    @State private var hasSavedArtwork = false
    @State private var showKeypadDetails = false
    @State private var showSaveEditor = false
    /// The library theme the user picked last; restored when the page opens.
    @AppStorage("Samae.passcodeSelectedThemeID") private var savedSelectionID = ""
    // Persisted value is the *applied* zoom. The slider is session state,
    // seeded from the applied value on appear, so an unapplied change does
    // not stick — reopening shows what is actually applied.
    @AppStorage("Samae.passcode.iconZoom") private var appliedZoom = 1.0
    @State private var iconZoom = 1.0
    @State private var keyImages: [Int: Data] = [:]   // digit -> normalized PNG (editable per key)
    @State private var pickingDigit: Int?
    @State private var keyPickerItem: PhotosPickerItem?
    private let library = LockScreenLibrary()
    private let keypadStore: KeypadThemeStore
    private let refreshSpringBoard: @MainActor () -> Void

    private struct OperationFeedback {
        let message: String
        let offersRefresh: Bool
    }

    init(keypadStore: KeypadThemeStore = .shared,
         refreshSpringBoard: @escaping @MainActor () -> Void) {
        self.keypadStore = keypadStore
        self.refreshSpringBoard = refreshSpringBoard
    }

    private var canApply: Bool {
        design.digits.count == 10 && systemKeypad?.canApply == true
            && !isCheckingSystemKeypad && systemKeypadCheckError == nil
    }

    var body: some View {
        Form {
            importSection
            previewSection
            if !keyImages.isEmpty { lockPreviewSection }
            if !keyImages.isEmpty { zoomSection }
            systemSection
            backupSection
            if systemKeypad != nil || systemKeypadCheckError != nil || !systemKeypadMessage.isEmpty {
                detailsSection
            }
            collection
            restoreSection
        }
        .disabled(busy || themeImport.isWorking)
        .navigationTitle(Text(verbatim: "Passcode Theme"))
        .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    confirmKeypadApply = true
                } label: {
                    Text(verbatim: "Apply")
                }
                .fontWeight(.semibold)
                .disabled(busy || themeImport.isBusy || !canApply)
                .accessibilityIdentifier("keypad-apply-button")
                .confirmationDialog(String("Apply this passcode theme?"), isPresented: $confirmKeypadApply) {
                    Button {
                        applySystemKeypad()
                    } label: {
                        Text(verbatim: "Apply")
                    }
                    .accessibilityIdentifier("keypad-confirm-apply")
                    Button(role: .cancel) {} label: {
                        Text(verbatim: "Cancel")
                    }
                } message: {
                    Text(verbatim: "Samae will save the existing key artwork, replace it with the imported images, and read the files back to verify the write.")
                }
            }
        }
        .overlay { if busy { busyOverlay } }
        .animation(.easeInOut(duration: 0.18), value: busy)
        .task { await reload() }
        .onAppear { iconZoom = appliedZoom }
        .task(id: systemKeypadCheckID) { [attempt = systemKeypadCheckID] in
            // A sheet dismissal may restart a view task. Only the initial
            // request or an explicit Retry starts a new inspection.
            guard startedSystemKeypadCheckID != attempt else { return }
            await prepareSystemKeypad(attempt: attempt)
        }
        .onReceive(themeImport.$output) { output in
            guard let output, themeImport.acknowledge(output.id) else { return }
            design.digits = output.digits
            name = output.title
            artworkName = output.filename
            systemKeypadMessage = ""
            selected = nil
            seedKeys()
            autoSaveImported(title: output.title, filename: output.filename)
        }
        .photosPicker(isPresented: Binding(get: { pickingDigit != nil },
                                           set: { if !$0 { pickingDigit = nil } }),
                      selection: $keyPickerItem, matching: .images)
        .onChange(of: keyPickerItem) { _, item in
            guard let item, let digit = pickingDigit else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                keyPickerItem = nil
                pickingDigit = nil
                if let data { setKey(digit, data) }
            }
        }
        .sheet(isPresented: $showPasscodeRepo) {
            ThemeRepoBrowser(kind: .passcode, onPasscode: { url in
                themeImport.importDownloaded(url, diagnosticContext: "repo")
            })
        }
        .sheet(item: $themeImport.presentation) { presentation in
            KeypadThemePicker(session: themeImport, attempt: presentation.id)
                .disabled(false)
                .onDisappear {
                    themeImport.pickerDismissed(attempt: presentation.id)
                }
        }
        .alert(Brand.name, isPresented: Binding(
            get: { feedback != nil },
            set: { if !$0 { feedback = nil } }
        ), presenting: feedback) { notice in
            if notice.offersRefresh {
                Button {
                    feedback = nil
                    refreshSpringBoard()
                } label: {
                    Text(verbatim: "Refresh SpringBoard")
                }
                .accessibilityIdentifier("keypad-refresh-springboard")
                Button(role: .cancel) {
                    feedback = nil
                } label: {
                    Text(verbatim: "Later")
                }
                .accessibilityIdentifier("keypad-refresh-later")
            } else {
                Button(role: .cancel) {
                    feedback = nil
                } label: {
                    Text(verbatim: "OK")
                }
                .accessibilityIdentifier("keypad-alert-ok")
            }
        } message: { notice in
            Text(verbatim: notice.message)
                .accessibilityIdentifier("keypad-operation-feedback")
        }
    }

    private var lockPreviewSection: some View {
        Section {
            PasscodeLockPreview(images: keyImages, zoom: CGFloat(iconZoom))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        } header: {
            Text(L("Lock Screen preview"))
        } footer: {
            Text(L("Approximate \u{2014} your device's own wallpaper and blur apply on the real Lock Screen."))
        }
        .themedCard()
    }

    private var zoomSection: some View {
        Section {
            HStack {
                Text(L("Icon zoom"))
                Spacer()
                Text(verbatim: String(format: "%.1f\u{00D7}", iconZoom))
                    .foregroundStyle(.secondary).monospacedDigit()
            }
            Slider(value: $iconZoom, in: 0.1...10, step: 0.1)
            if iconZoom != 1 {
                Button(L("Reset zoom")) { iconZoom = 1 }
            }
        } footer: {
            Text(L("Scale the themed image inside each key (0.1\u{00D7}\u{2013}10\u{00D7})."))
        }
        .themedCard()
    }

    private var importSection: some View {
        Section {
            Button {
                feedback = nil
                themeImport.present(diagnosticContext: "\(Brand.name) \(Brand.version) build=\(Brand.build)")
            } label: {
                actionLabel("Import Theme", systemImage: "square.and.arrow.down")
            }
            .accessibilityIdentifier("keypad-import-button")
            Button {
                feedback = nil
                showPasscodeRepo = true
            } label: {
                actionLabel("Browse Passcode Themes", systemImage: "square.grid.2x2")
            }
            .disabled(themeImport.isBusy)
            importStatus
        } header: {
            Text(verbatim: "Import")
        } footer: {
            Text(verbatim: "Choose a .passthm or ZIP archive containing all 10 key images, 0–9.")
        }
        .themedCard()
    }

    private var previewSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: keyImages.isEmpty ? "No keys yet"
                     : (artworkName.isEmpty ? "Custom theme" : artworkName))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("keypad-theme-title")
                Text(verbatim: "\(keyImages.count) of 10 key images")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "Key images"))
                    .accessibilityValue(Text(verbatim: String(keyImages.count)))
                    .accessibilityIdentifier("keypad-preview-count")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 12) {
                ForEach(0..<10, id: \.self) { digit in
                    keyPickCell(digit)
                }
            }
            .frame(maxWidth: 360)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)

            if !keyImages.isEmpty {
                Button(role: .destructive) {
                    keyImages = [:]
                    design = LockScreenDesign()
                    name = ""
                    artworkName = ""
                    selected = nil
                    savedSelectionID = ""
                    systemKeypadMessage = ""
                    themeImport.clearFeedback()
                } label: {
                    actionLabel("Remove all keys", systemImage: "xmark.circle")
                }
                .accessibilityIdentifier("keypad-remove-button")
            }
        } header: {
            Text(verbatim: "Current Theme")
        } footer: {
            Text(L("Tap a key to add or change its image. Fill all 10 to apply."))
        }
        .themedCard()
    }

    private func keyPickCell(_ digit: Int) -> some View {
        Button {
            feedback = nil
            pickingDigit = digit
        } label: {
            VStack(spacing: 4) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color(white: 0.45))
                    if let data = keyImages[digit], let img = UIImage(data: data) {
                        Image(uiImage: img).resizable().scaledToFit().scaleEffect(CGFloat(iconZoom))
                    } else {
                        Image(systemName: "plus").font(.title3).foregroundStyle(.white.opacity(0.9))
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(keyImages[digit] != nil ? Color.accentColor.opacity(0.7) : .clear, lineWidth: 2))
                Text(verbatim: String(digit)).font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }

    @ViewBuilder private var importStatus: some View {
        switch themeImport.phase {
        case .idle:
            EmptyView()
        case .choosing:
            Text(verbatim: "Choose a .passthm or ZIP file in Files.")
                .font(.footnote).foregroundStyle(.secondary)
        case .reading:
            HStack {
                ProgressView()
                Text(verbatim: "Reading selected theme…")
            }
            .font(.footnote)
        case .decoding:
            HStack {
                ProgressView()
                Text(verbatim: "Checking 0–9 key images…")
            }
            .font(.footnote)
        case .succeeded:
            actionLabel("Imported 10 keys from \(themeImport.filename).", systemImage: "checkmark.circle.fill")
                .font(.footnote).foregroundStyle(.green)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: "Imported 10 keys from \(themeImport.filename)."))
                .accessibilityIdentifier("keypad-import-success")
        case .cancelled:
            Text(verbatim: "Theme import cancelled.")
                .font(.footnote).foregroundStyle(.secondary)
        case .failed:
            VStack(alignment: .leading, spacing: 5) {
                actionLabel("Theme import failed", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.red)
                Text(verbatim: themeImport.failureMessage).textSelection(.enabled)
            }
            .font(.footnote)
            .accessibilityIdentifier("keypad-import-error")
        }
    }

    private var systemSection: some View {
        Section {
            if isCheckingSystemKeypad || startedSystemKeypadCheckID == nil {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(verbatim: "Preparing system keypad…")
                }
                .font(.footnote)
                .accessibilityIdentifier("keypad-check-progress")
            } else if let systemKeypadCheckError {
                VStack(alignment: .leading, spacing: 5) {
                    actionLabel("System keypad check failed", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.red)
                    Text(verbatim: systemKeypadCheckError).textSelection(.enabled)
                }
                .font(.footnote)
                .accessibilityIdentifier("keypad-check-error")
                Button {
                    guard !busy, !isCheckingSystemKeypad, !themeImport.isBusy else { return }
                    systemKeypadCheckID = UUID()
                } label: {
                    actionLabel("Retry", systemImage: "arrow.clockwise")
                }
                .disabled(busy || isCheckingSystemKeypad || themeImport.isBusy)
                .accessibilityIdentifier("keypad-check-retry")
            } else if systemKeypad?.canApply == true {
                actionLabel("System keypad ready", systemImage: "checkmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.green)
                    .accessibilityIdentifier("keypad-check-result")
                Text(verbatim: foundKeypadSummary)
                    .font(.caption).foregroundStyle(.secondary)
            }
        } header: {
            Text(verbatim: "System Keypad")
        } footer: {
            Text(verbatim: applyReadiness)
        }
        .themedCard()
    }

    private var backupSection: some View {
        Section {
            LabeledContent {
                Text(verbatim: hasSavedArtwork ? "Available" : "Not created yet")
                    .foregroundStyle(.secondary)
            } label: {
                Text(verbatim: "Saved Key Artwork")
            }
        } header: {
            Text(verbatim: "Backup")
        } footer: {
            Text(verbatim: "The saved artwork is the state before the first Samae apply. It may include a theme applied by EnsWilde or another app. Later changes keep that saved copy.")
        }
        .themedCard()
    }

    private var restoreSection: some View {
        Section {
            Button(role: .destructive) {
                confirmKeypadRestore = true
            } label: {
                actionLabel("Restore original passcode theme", systemImage: "arrow.uturn.backward")
            }
            // Backup availability is refreshed even when Apply fails. Restore
            // does not depend on a successful system check or an imported theme.
            .disabled(!hasSavedArtwork || isCheckingSystemKeypad || startedSystemKeypadCheckID == nil)
            .accessibilityIdentifier("keypad-restore-button")
            .confirmationDialog(String("Restore original passcode theme?"), isPresented: $confirmKeypadRestore) {
                Button(role: .destructive) {
                    restoreSystemKeypad()
                } label: {
                    Text(verbatim: "Restore original passcode theme")
                }
                .accessibilityIdentifier("keypad-confirm-restore")
                Button(role: .cancel) {} label: {
                    Text(verbatim: "Cancel")
                }
            } message: {
                Text(verbatim: "This restores the artwork saved before the first Samae apply. It may include a theme applied by EnsWilde or another app.")
            }
        }
        .themedCard()
    }

    private var detailsSection: some View {
        Section {
            if !operationSummary.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: "Last Result")
                    Text(verbatim: operationSummary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
            DisclosureGroup(isExpanded: $showKeypadDetails) {
                VStack(alignment: .leading, spacing: 12) {
                    if let systemKeypadCheckError {
                        Text(verbatim: systemKeypadCheckError)
                    }
                    if !systemKeypadMessage.isEmpty {
                        Text(verbatim: systemKeypadMessage)
                    }
                    if let systemKeypad {
                        if !systemKeypad.directories.isEmpty {
                            Text(verbatim: systemKeypad.directories.joined(separator: "\n"))
                                .font(.caption.monospaced())
                        }
                        if !systemKeypad.issues.isEmpty {
                            Text(verbatim: systemKeypad.issues.joined(separator: "\n\n"))
                        }
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            } label: {
                actionLabel("Diagnostics", systemImage: "doc.text.magnifyingglass")
            }
            .accessibilityIdentifier("keypad-diagnostics")
        }
        .themedCard()
    }

    private var applyReadiness: String {
        if isCheckingSystemKeypad || startedSystemKeypadCheckID == nil {
            return "You can import a theme while the system keypad is being prepared."
        }
        if systemKeypadCheckError != nil { return "Retry preparation to enable Apply. Your imported theme is kept." }
        if design.digits.count != 10 { return "Import all 10 key images before applying a theme." }
        return "Apply uses the existing system image sizes. Check your Lock Screen after applying to confirm the appearance."
    }

    private var foundKeypadSummary: String {
        guard let systemKeypad else { return "" }
        let folders = systemKeypad.directories.count
        return "Found \(systemKeypad.targetCount) key images in \(folders) \(folders == 1 ? "folder" : "folders")."
    }

    private var operationSummary: String {
        // Keep the result and recovery status visible; full paths remain in
        // Diagnostics. Omitting a path must not hide the lines that follow it.
        systemKeypadMessage.split(separator: "\n")
            .filter { !String($0).trimmingCharacters(in: .whitespaces).hasPrefix("/") }
            .prefix(4)
            .joined(separator: "\n")
    }

    private func prepareSystemKeypad(attempt: UUID) async {
        guard attempt == systemKeypadCheckID, !Task.isCancelled, !isCheckingSystemKeypad else { return }
        startedSystemKeypadCheckID = attempt
        guard !busy else {
            systemKeypadCheckError = "Another operation is in progress. Retry preparation when it finishes."
            return
        }
        isCheckingSystemKeypad = true
        systemKeypad = nil
        systemKeypadCheckError = nil
        let store = keypadStore
        defer {
            if systemKeypadCheckID == attempt {
                isCheckingSystemKeypad = false
                hasSavedArtwork = store.hasBackup
            }
        }
        let inspection = Task.detached(priority: .userInitiated) {
            try Task.checkCancellation()
            return try store.inspect()
        }
        do {
            let snapshot = try await withTaskCancellationHandler {
                try await inspection.value
            } onCancel: {
                inspection.cancel()
            }
            try Task.checkCancellation()
            guard systemKeypadCheckID == attempt else { return }
            acceptSystemKeypad(snapshot)
        } catch {
            guard systemKeypadCheckID == attempt else { return }
            systemKeypad = nil
            systemKeypadCheckError = Task.isCancelled || error is CancellationError
                ? "System keypad preparation was interrupted. Tap Retry."
                : PasscodeThemeErrorText.message(error)
        }
    }

    private func acceptSystemKeypad(_ snapshot: KeypadThemeStore.Snapshot) {
        systemKeypad = snapshot
        systemKeypadCheckError = snapshot.canApply ? nil
            : (snapshot.issues.isEmpty
               ? "A complete supported set of system key images is unavailable."
               : snapshot.issues.joined(separator: "\n\n"))
    }

    private func refreshSystemKeypadAfterOperation() async {
        let store = keypadStore
        do {
            let snapshot = try await Task.detached { try store.inspect() }.value
            acceptSystemKeypad(snapshot)
        } catch {
            systemKeypad = nil
            systemKeypadCheckError = PasscodeThemeErrorText.message(error)
        }
    }

    /// Rebuilds the editable per-key buffer from the committed design.
    private func seedKeys() {
        keyImages = Dictionary(uniqueKeysWithValues:
            design.digits.enumerated().map { ($0.offset, $0.element) })
    }

    /// The design holds the complete set only; a partial edit clears it so
    /// Apply/Save stay gated until all ten keys exist.
    private func commitKeys() {
        design.digits = keyImages.count == 10 ? (0...9).compactMap { keyImages[$0] } : []
    }

    /// Normalizes a picked image to a passcode key PNG and assigns it to a digit.
    private func setKey(_ digit: Int, _ raw: Data) {
        guard let normalized = try? ThemeImages.thumbnail(raw) else {
            feedback = OperationFeedback(message: L("Could not use that image."), offersRefresh: false)
            return
        }
        keyImages[digit] = normalized
        artworkName = ""          // a hand-edited set is no longer the imported/saved one
        selected = nil
        savedSelectionID = ""
        commitKeys()
    }

    private func applySystemKeypad() {
        guard canApply, !isCheckingSystemKeypad else { return }
        let digits = design.digits, store = keypadStore, z = CGFloat(iconZoom)
        perform(title: "Applying passcode theme…") {
            systemKeypadMessage = ""
            do {
                let report = try await Task.detached { try store.apply(digits: digits, zoom: z) }.value
                appliedZoom = iconZoom
                systemKeypadMessage = "Applied and verified \(report.fileCount) key images."
                await refreshSystemKeypadAfterOperation()
                offerOptionalRefresh()
            } catch {
                systemKeypad = nil
                systemKeypadCheckError = "The previous operation failed. Retry preparation before applying again."
                systemKeypadMessage = PasscodeThemeErrorText.message(error)
                showKeypadDetails = true
                throw error
            }
        }
    }

    private func restoreSystemKeypad() {
        guard !isCheckingSystemKeypad, startedSystemKeypadCheckID != nil else { return }
        let store = keypadStore
        perform(title: "Restoring passcode theme…") {
            systemKeypadMessage = ""
            do {
                let report = try await Task.detached { try store.restore() }.value
                systemKeypadMessage = "Restored and verified \(report.fileCount) saved key images."
                if !report.skippedPaths.isEmpty {
                    systemKeypadMessage += "\nSkipped \(report.skippedPaths.count) missing cache files. Their backups were kept."
                    systemKeypadMessage += "\n" + report.skippedPaths.joined(separator: "\n")
                }
                await refreshSystemKeypadAfterOperation()
                offerOptionalRefresh()
            } catch {
                systemKeypad = nil
                systemKeypadCheckError = "The previous operation failed. Retry preparation before applying again."
                systemKeypadMessage = PasscodeThemeErrorText.message(error)
                showKeypadDetails = true
                throw error
            }
        }
    }

    private var collection: some View {
        Section {
            DisclosureGroup(isExpanded: $showSaveEditor) {
                TextField(text: $name) {
                    Text(verbatim: "Theme name")
                }
                .onChange(of: name) { _, newValue in name = String(newValue.prefix(48)) }
                .submitLabel(.done)
                .accessibilityIdentifier("lockscreen-theme-name")
                Button {
                    let snapshot = design, title = name, store = library
                    perform {
                        let item = try await Task.detached { try store.save(snapshot, name: title) }.value
                        await reload()
                        selected = (item.id, design)
                        savedSelectionID = item.id.uuidString
                        artworkName = item.name
                        name = ""
                        showSaveEditor = false
                    }
                } label: {
                    actionLabel("Save as New Theme", systemImage: "square.and.arrow.down")
                }
                .disabled(design.digits.count != 10 || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("lockscreen-save-button")
            } label: {
                actionLabel("Save Current Theme", systemImage: "plus.circle")
            }
            .disabled(design.digits.count != 10)
            .accessibilityIdentifier("lockscreen-save-editor")
            if items.isEmpty {
                Text(verbatim: "No saved themes yet")
                    .foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                Button {
                    let store = library
                    perform {
                        design = try await Task.detached { try store.load(item) }.value
                        seedKeys()
                        name = item.name
                        artworkName = item.name
                        systemKeypadMessage = ""
                        selected = (item.id, design)
                        savedSelectionID = item.id.uuidString
                        themeImport.clearFeedback()
                    }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "square.stack.fill")
                            .foregroundStyle(.blue)
                            .accessibilityHidden(true)
                        Text(verbatim: item.name)
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if selected?.id == item.id && selected?.design == design {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        }
                    }
                }
                .accessibilityIdentifier("lockscreen-saved-\(item.id.uuidString)")
                .accessibilityValue(Text(verbatim: selected?.id == item.id && selected?.design == design ? "Selected" : ""))
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) {
                        deleteTheme(item)
                    } label: {
                        Label { Text(verbatim: "Delete") } icon: { Image(systemName: "trash") }
                    }
                    .tint(.red)
                }
            }
        } header: {
            Text(verbatim: "Theme Library")
        } footer: {
            Text(verbatim: "Themes are saved on this device. Swipe left to delete.")
        }
        .themedCard()
    }

    /// Swipe-to-delete removes the theme right away (no extra menu).
    private func deleteTheme(_ item: LockScreenLibrary.Item) {
        let store = library
        withAnimation { items.removeAll { $0.id == item.id } }
        if selected?.id == item.id { selected = nil }
        if savedSelectionID == item.id.uuidString { savedSelectionID = "" }
        Task {
            do { try await Task.detached { try store.delete(item) }.value }
            catch {
                feedback = OperationFeedback(message: PasscodeThemeErrorText.message(error), offersRefresh: false)
            }
            await reload()
        }
    }

    private func actionLabel(_ title: String, systemImage: String) -> some View {
        Label {
            Text(verbatim: title)
        } icon: {
            Image(systemName: systemImage)
        }
    }

    private func offerOptionalRefresh() {
        // This is called only after the store has verified a successful Apply
        // or Restore. File verification does not prove the Lock Screen reloaded.
        feedback = OperationFeedback(
            message: operationSummary + "\n\nCheck your Lock Screen. If the previous artwork is still visible, choose Refresh SpringBoard. Otherwise, choose Later.",
            offersRefresh: true
        )
    }

    // Match the shared BusyOverlay used by Status Bar and System Tweaks while
    // keeping this production view independently compilable in the UI harness.
    private var busyOverlay: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            HStack(spacing: 10) {
                ProgressView()
                Text(verbatim: busyTitle).font(.subheadline.weight(.medium))
            }
            .padding(18)
            .frame(maxWidth: 300, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16)
        }
    }

    private func reload() async {
        let store = library
        defer { hasSavedArtwork = keypadStore.hasBackup }
        do { items = try await Task.detached { try store.list() }.value }
        catch {
            feedback = OperationFeedback(message: PasscodeThemeErrorText.message(error), offersRefresh: false)
            return
        }
        await restoreSavedSelection()
    }

    /// Re-selects the theme the user picked last time, so leaving the page or
    /// relaunching the app keeps it selected.
    private func restoreSavedSelection() async {
        guard design.digits.isEmpty, !savedSelectionID.isEmpty else { return }
        guard let id = UUID(uuidString: savedSelectionID),
              let item = items.first(where: { $0.id == id }) else {
            savedSelectionID = "" // the theme was deleted
            return
        }
        let store = library
        guard let loaded = try? await Task.detached(operation: { try store.load(item) }).value,
              design.digits.isEmpty else { return }
        design = loaded
        seedKeys()
        name = item.name
        artworkName = item.name
        selected = (item.id, loaded)
    }

    /// Every imported theme (file or online) goes into the Theme Library and
    /// becomes the selection. Re-importing the same theme reuses its entry.
    private func autoSaveImported(title: String, filename: String) {
        guard design.digits.count == 10 else { return }
        let snapshot = design
        var themeName = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if themeName.isEmpty {
            themeName = (filename as NSString).deletingPathExtension
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if themeName.isEmpty { themeName = "Imported theme" }
        let finalName = String(themeName.prefix(48))
        let store = library
        Task {
            do {
                let item = try await Task.detached {
                    try Self.saveOrReuse(snapshot, name: finalName, in: store)
                }.value
                items = (try? await Task.detached { try store.list() }.value) ?? items
                guard design == snapshot else { return } // user moved on meanwhile
                selected = (item.id, snapshot)
                savedSelectionID = item.id.uuidString
                artworkName = item.name
            } catch {
                feedback = OperationFeedback(message: PasscodeThemeErrorText.message(error), offersRefresh: false)
            }
        }
    }

    private nonisolated static func saveOrReuse(_ design: LockScreenDesign, name: String,
                                                in store: LockScreenLibrary) throws -> LockScreenLibrary.Item {
        for item in try store.list() where item.name == name {
            if let existing = try? store.load(item), existing == design { return item }
        }
        return try store.save(design, name: name)
    }

    private func perform(title: String = "Working…", _ operation: @escaping @MainActor () async throws -> Void) {
        guard !busy, !themeImport.isBusy else { return }
        feedback = nil
        busyTitle = title
        busy = true
        Task {
            defer {
                hasSavedArtwork = keypadStore.hasBackup
                busy = false
            }
            do { try await operation() }
            catch {
                feedback = OperationFeedback(message: PasscodeThemeErrorText.message(error), offersRefresh: false)
            }
        }
    }
}

private struct PasscodeLockPreview: View {
    let images: [Int: Data]     // digit -> image data
    var zoom: CGFloat = 1

    private let keySize: CGFloat = 70
    private let letters: [Int: String] =
        [2: "ABC", 3: "DEF", 4: "GHI", 5: "JKL", 6: "MNO", 7: "PQRS", 8: "TUV", 9: "WXYZ", 0: "+"]
    private var rows: [[Int]] { [[1, 2, 3], [4, 5, 6], [7, 8, 9], [-1, 0, -2]] }

    var body: some View {
        VStack(spacing: 0) {
            dynamicIsland
                .padding(.top, 12)

            Spacer(minLength: 20)

            Text(L("Enter Passcode"))
                .font(.title3)
                .foregroundStyle(.white)
            HStack(spacing: 20) {
                ForEach(0..<6, id: \.self) { _ in
                    Circle().strokeBorder(.white.opacity(0.95), lineWidth: 1.5)
                        .frame(width: 13, height: 13)
                }
            }
            .padding(.top, 16)

            Spacer(minLength: 26)

            VStack(spacing: 17) {
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 22) {
                        ForEach(row, id: \.self) { d in
                            if d < 0 {
                                Color.clear.frame(width: keySize, height: keySize)
                            } else {
                                keyView(d)
                            }
                        }
                    }
                }
            }

            Spacer(minLength: 22)

            HStack {
                Text(L("Emergency"))
                Spacer()
                Text(L("Cancel"))
            }
            .font(.callout)
            .foregroundStyle(.white)
            .padding(.horizontal, 26)
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity)
        .background(previewWallpaper)
        .clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous)
            .strokeBorder(.white.opacity(0.08), lineWidth: 1))
        .frame(maxWidth: 300)
    }

    // Night-wallpaper-ish backdrop so the glass keys read as glass. The real
    // Lock Screen shows the device's own wallpaper and blur.
    private var previewWallpaper: some View {
        LinearGradient(
            colors: [Color(red: 0.13, green: 0.16, blue: 0.24),
                     Color(red: 0.07, green: 0.09, blue: 0.15),
                     Color(red: 0.03, green: 0.04, blue: 0.08)],
            startPoint: .top, endPoint: .bottom)
    }

    private var dynamicIsland: some View {
        Capsule(style: .continuous)
            .fill(.black)
            .frame(width: 128, height: 34)
            .overlay(
                HStack {
                    Image(systemName: "lock.fill")
                        .font(.footnote)
                        .foregroundStyle(.white)
                    Spacer()
                    Image(systemName: "faceid")
                        .font(.body)
                        .foregroundStyle(.green)
                }
                .padding(.horizontal, 12)
            )
    }

    // Liquid-glass key bubble: frosted translucent circle, bright specular rim,
    // top highlight and soft shadow — matching the real passcode keys.
    private var glassBubble: some View {
        Circle()
            .fill(.ultraThinMaterial)
            .overlay(Circle().fill(.white.opacity(0.05)))
            .overlay(
                Circle().strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.9),
                                            .white.opacity(0.18),
                                            .white.opacity(0.4)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 1.2)
            )
            .overlay(
                Ellipse()
                    .fill(.white.opacity(0.22))
                    .frame(width: keySize * 0.5, height: keySize * 0.28)
                    .blur(radius: 6)
                    .offset(y: -keySize * 0.22)
                    .blendMode(.plusLighter)
            )
            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
    }

    @ViewBuilder private func keyView(_ d: Int) -> some View {
        glassBubble
            .overlay(
                Group {
                    if let data = images[d], let image = UIImage(data: data) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .scaleEffect(zoom)
                            .padding(keySize * 0.06)
                    } else {
                        VStack(spacing: 1) {
                            Text(verbatim: String(d))
                                .font(.system(size: 32, weight: .regular, design: .rounded))
                                .foregroundStyle(.white)
                            if d != 0, let l = letters[d] {
                                Text(verbatim: l)
                                    .font(.system(size: 10, weight: .semibold))
                                    .tracking(1.5)
                                    .foregroundStyle(.white.opacity(0.9))
                            }
                        }
                    }
                }
                .frame(width: keySize, height: keySize)
                .clipShape(Circle())
            )
            .frame(width: keySize, height: keySize)
    }
}

/// Request an app-local document copy and immediately hand it to the import
/// session. Some Files providers
/// report an undeclared .passthm as an item rather than public.data, so filter the
/// extension and archive contents after selection instead of disabling the file.
@MainActor
private struct KeypadThemePicker: UIViewControllerRepresentable {
    let session: KeypadThemeImportSession
    let attempt: UUID

    func makeCoordinator() -> Coordinator { Coordinator(session: session, attempt: attempt) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let session: KeypadThemeImportSession
        private let attempt: UUID
        private var completed = false

        init(session: KeypadThemeImportSession, attempt: UUID) {
            self.session = session
            self.attempt = attempt
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard !completed else { return }
            completed = true
            session.select(urls, attempt: attempt)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            guard !completed else { return }
            completed = true
            session.cancel(attempt: attempt)
        }
    }
}
