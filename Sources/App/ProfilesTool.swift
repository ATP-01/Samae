// SPDX-License-Identifier: GPL-3.0-only
//
//  ProfilesTool.swift
//  Edit the on-device configuration-profile "allow*" switches.
//

import SwiftUI

struct ProfilesTool: View {
    var body: some View {
        List {
            Section {
                ForEach(ProfileFile.allCases) { file in
                    NavigationLink {
                        ProfileEditor(file: file)
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(file.title)
                            Text(verbatim: file.rawValue)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                Text(L("Edit the restriction and supervision switches stored in the device configuration profiles. Originals are backed up before the first change."))
            }
        }
        .navigationTitle(L("Configuration Profiles"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ProfileEditor: View {
    let file: ProfileFile

    @State private var options: [ProfileOption] = []
    @State private var working: [String: Bool] = [:]
    @State private var original: [String: Bool] = [:]
    @State private var query = ""
    @State private var loading = true
    @State private var busy = false
    @State private var hasBackup = false
    @State private var confirmRestore = false
    @State private var alert: AlertKind?

    private enum AlertKind: Identifiable {
        case applied, error(String)
        var id: String { switch self { case .applied: return "a"; case .error(let m): return "e" + m } }
    }

    private var changes: [String: Bool] {
        working.filter { key, value in original[key] != value }
    }

    private var filtered: [ProfileOption] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return options }
        return options.filter {
            $0.key.localizedCaseInsensitiveContains(q) || Self.title(for: $0.key).localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        List {
            if file.needsReboot {
                Section {
                    Label(L("Changes here take effect after you reboot the device."), systemImage: "arrow.clockwise.circle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
            if loading {
                Section { HStack { ProgressView(); Text(L("Loading…")) } }
            } else if options.isEmpty {
                Section { Text(L("No editable switches were found.")).foregroundStyle(.secondary) }
            } else {
                Section {
                    ForEach(filtered) { option in
                        Toggle(isOn: binding(for: option.key)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: Self.title(for: option.key))
                                Text(verbatim: option.key)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text(String(format: L("%d switches"), options.count))
                }
            }

            if hasBackup {
                Section {
                    Button(role: .destructive) { confirmRestore = true } label: {
                        Label(L("Restore original"), systemImage: "arrow.uturn.backward")
                    }
                    .disabled(busy)
                }
            }
        }
        .searchable(text: $query, prompt: Text(L("Search switches")))
        .navigationTitle(Text(verbatim: file.rawValue))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Apply")) { apply() }
                    .fontWeight(.semibold)
                    .disabled(busy || changes.isEmpty)
            }
        }
        .overlay {
            if busy {
                ProgressView().padding(20)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task { await load() }
        .alert(L("Restore original profile?"), isPresented: $confirmRestore) {
            Button(L("Restore"), role: .destructive) { restore() }
            Button(L("Cancel"), role: .cancel) {}
        } message: {
            Text(L("Writes the backed-up copy from before your first edit.")
                 + (file.needsReboot ? " " + L("Reboot to apply.") : ""))
        }
        .alert(item: $alert) { kind in
            switch kind {
            case .applied:
                return Alert(title: Text(Brand.name),
                             message: Text(file.needsReboot
                                            ? L("Saved. Reboot your device to apply the changes.")
                                            : L("Saved.")),
                             dismissButton: .default(Text(L("OK"))))
            case .error(let message):
                return Alert(title: Text(Brand.name), message: Text(message),
                             dismissButton: .default(Text(L("OK"))))
            }
        }
    }

    private func binding(for key: String) -> Binding<Bool> {
        Binding(
            get: { working[key] ?? false },
            set: { working[key] = $0 }
        )
    }

    private func load() async {
        loading = true
        let target = file
        let result: Result<[ProfileOption], Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try ProfileStore.options(target)) }
            catch { return .failure(error) }
        }.value
        hasBackup = ProfileStore.hasBackup(file)
        loading = false
        switch result {
        case .success(let opts):
            options = opts
            let map = Dictionary(uniqueKeysWithValues: opts.map { ($0.key, $0.value) })
            original = map
            working = map
        case .failure(let error):
            alert = .error(error.localizedDescription)
        }
    }

    private func apply() {
        guard !busy else { return }
        let target = file, delta = changes
        busy = true
        Task {
            let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
                do { try ProfileStore.apply(target, changes: delta) { SamaeLog.shared.append("[profile] \($0)") }
                    return .success(()) }
                catch { return .failure(error) }
            }.value
            busy = false
            switch result {
            case .success:
                original = working
                hasBackup = ProfileStore.hasBackup(file)
                alert = .applied
            case .failure(let error):
                alert = .error(error.localizedDescription)
            }
        }
    }

    private func restore() {
        guard !busy else { return }
        let target = file
        busy = true
        Task {
            let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
                do { try ProfileStore.restore(target) { SamaeLog.shared.append("[profile] \($0)") }
                    return .success(()) }
                catch { return .failure(error) }
            }.value
            busy = false
            if case .failure(let error) = result { alert = .error(error.localizedDescription); return }
            await load()
            alert = .applied
        }
    }

    /// Turns a camelCase restriction key into a readable label, e.g.
    /// "allowCamera" → "Allow Camera", "safariAllowPopups" → "Safari Allow Popups".
    static func title(for key: String) -> String {
        var out = ""
        for (index, ch) in key.enumerated() {
            if index > 0, ch.isUppercase || ch.isNumber,
               let prev = out.last, !prev.isUppercase || ch.isNumber {
                out.append(" ")
            }
            out.append(ch)
        }
        return out.prefix(1).uppercased() + out.dropFirst()
    }
}
