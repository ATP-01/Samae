// SPDX-License-Identifier: GPL-3.0-only
//
//  UIKitTool.swift
//  Writes private UIKit preference keys into a chosen preference domain —
//  .GlobalPreferences (all apps), a system app such as com.apple.Preferences,
//  or a user app's own container — through hotd0g. Experimental.
//

import SwiftUI

struct UIKitKey: Identifiable {
    let key: String
    let title: String
    let detail: String
    var id: String { key }
}

enum UIKitCatalog {
    static let keys: [UIKitKey] = [
        UIKitKey(key: "_UIConstraintBasedLayoutPlaySoundWhenEngaged",
                 title: "Play sound when constraints engage",
                 detail: "Plays a sound whenever Auto Layout engages in the selected app (e.g. com.apple.Preferences for Settings)."),
        UIKitKey(key: "_UIConstraintBasedLayoutPlaySoundOnUnsatisfiable",
                 title: "Play sound on unsatisfiable constraints",
                 detail: "Plays a sound when the selected app hits an unsatisfiable-constraints break."),
        UIKitKey(key: "BarUseDynamicType",
                 title: "Bars use Dynamic Type",
                 detail: "Lets bar text follow Dynamic Type in the selected app."),
        UIKitKey(key: "UIMotionEffectsEnabled",
                 title: "Motion effects enabled",
                 detail: "Toggles UIKit parallax motion effects for the selected app."),
        UIKitKey(key: "BarAppearanceVersion",
                 title: "Bar appearance version",
                 detail: "Sets the UIKit bar appearance version flag for the selected app."),
        UIKitKey(key: "UseDesktopNavigationBar",
                 title: "Desktop navigation bar",
                 detail: "Uses the desktop-style navigation bar in the selected app."),
    ]
}

/// Reads and writes a preference-domain plist for an arbitrary bundle ID via
/// hotd0g, resolving the right on-disk location for global, system and user apps.
enum UIKitDefaultsStore {
    /// Returns the plist path to write and the subtree to grant.
    static func resolve(_ bid: String) -> (path: String, grant: String) {
        let b = bid.trimmingCharacters(in: .whitespacesAndNewlines)
        func mobile(_ d: String) -> (String, String) {
            ("/private/var/mobile/Library/Preferences/\(d).plist", "/private/var/mobile/Library")
        }
        if b.isEmpty || b == ".GlobalPreferences" { return mobile(".GlobalPreferences") }
        // System apps read their preferences from the shared mobile domain.
        if b.hasPrefix("com.apple.") { return mobile(b) }
        // Third-party apps keep preferences inside their data container.
        if let c = ContainerLookup.dataContainer(forApp: b) {
            return (c + "/Library/Preferences/\(b).plist", c)
        }
        return mobile(b)
    }

    static func read(_ bid: String) -> [String: Any] {
        let (path, grant) = resolve(bid)
        _ = try? Hotd0g.grant(grant)
        guard let data = (try? Hotd0g.readOptional(path)) ?? nil,
              let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = obj as? [String: Any] else { return [:] }
        return dict
    }

    @discardableResult
    static func apply(bid: String, set: [String: Any], remove: Set<String>,
                      log: (String) -> Void) throws -> Bool {
        let (path, grant) = resolve(bid)
        try Hotd0g.grant(grant)
        var dict: [String: Any] = [:]
        if let data = (try? Hotd0g.readOptional(path)) ?? nil,
           let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
           let d = obj as? [String: Any] { dict = d }
        for (k, v) in set { dict[k] = v }
        for k in remove { dict.removeValue(forKey: k) }
        let out = try PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
        try Hotd0g.writeCreating(path, out)
        log("wrote +\(set.count)/-\(remove.count) key(s) to \(path)")
        guard let back = (try? Hotd0g.readOptional(path)) ?? nil,
              let robj = try? PropertyListSerialization.propertyList(from: back, options: [], format: nil),
              let rdict = robj as? [String: Any] else { return false }
        for (k, v) in set where !((rdict[k] as? NSObject)?.isEqual(v as? NSObject) ?? false) { return false }
        for k in remove where rdict[k] != nil { return false }
        return true
    }
}

@MainActor
final class UIKitDefaultsModel: ObservableObject {
    @Published var bundleID = ""        // "" == .GlobalPreferences
    @Published var enabled: [String: Bool] = [:]
    @Published var busy = false
    @Published var alert: String?
    @Published var apps: [AppCatalog.Entry] = []
    private var loaded: [String: Bool] = [:]

    func loadApps() {
        apps = AppCatalog.entries()
            .filter { !$0.bundleID.isEmpty && $0.bundleID.contains(".") }
            .sorted {
                let a = $0.name.isEmpty ? $0.bundleID : $0.name
                let b = $1.name.isEmpty ? $1.bundleID : $1.name
                return a.localizedCaseInsensitiveCompare(b) == .orderedAscending
            }
    }

    func reload() async {
        let bid = bundleID
        let dict = await Task.detached(priority: .userInitiated) { UIKitDefaultsStore.read(bid) }.value
        var en: [String: Bool] = [:]
        for k in UIKitCatalog.keys { en[k.key] = dict[k.key] != nil }
        enabled = en
        loaded = en
    }

    func apply() async {
        guard !busy else { return }
        busy = true
        let bid = bundleID, en = enabled, base = loaded
        let result: Result<Bool, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var set: [String: Any] = [:]
                var remove: Set<String> = []
                for k in UIKitCatalog.keys {
                    let want = en[k.key] == true
                    let was = base[k.key] == true
                    if want && !was { set[k.key] = NSNumber(value: 1) }
                    else if !want && was { remove.insert(k.key) }
                }
                if set.isEmpty && remove.isEmpty { return .success(true) }
                let ok = try UIKitDefaultsStore.apply(bid: bid, set: set, remove: remove) {
                    SamaeLog.shared.append("[uikit] " + $0)
                }
                return .success(ok)
            } catch {
                return .failure(error)
            }
        }.value
        busy = false
        switch result {
        case .success(true):
            alert = L("Applied. Restart the affected app (or respring) to load the change.")
        case .success(false):
            alert = L("Wrote the values, but couldn\u{2019}t verify them on disk.")
        case .failure(let e):
            alert = L("Failed: ") + e.localizedDescription
        }
        await reload()
    }
}

struct UIKitTool: View {
    @AppStorage(AppThemeStore.key) private var themeID = "default"
    @StateObject private var model = UIKitDefaultsModel()
    @State private var showPicker = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Target preference domain")).font(.headline)
                    TextField(L(".GlobalPreferences (all apps)"), text: $model.bundleID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit { Task { await model.reload() } }
                    HStack {
                        Button {
                            model.bundleID = ""
                            Task { await model.reload() }
                        } label: {
                            Label(L("All apps (global)"), systemImage: "globe")
                        }
                        Spacer()
                        Button { showPicker = true } label: {
                            Label(L("Choose app"), systemImage: "square.grid.2x2")
                        }
                    }
                    .font(.footnote)
                    Text(model.bundleID.isEmpty
                         ? L("Writing to .GlobalPreferences affects every app.")
                         : String(format: L("Target: %@"), model.bundleID))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            } footer: {
                Text(L("Pick a system app (e.g. com.apple.Preferences) or a user app, or leave empty for all apps. Enabling a key writes it to that domain; disabling removes it. Experimental."))
                    .font(.footnote)
            }
            .themedCard()

            Section(L("UIKit keys")) {
                ForEach(UIKitCatalog.keys) { k in
                    Toggle(isOn: Binding(
                        get: { model.enabled[k.key] ?? false },
                        set: { model.enabled[k.key] = $0 }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(L(k.title))
                            Text(L(k.detail)).font(.caption).foregroundStyle(.secondary)
                            Text(verbatim: k.key).font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    .disabled(model.busy)
                }
            }
            .themedCard()
        }
        .navigationTitle(L("UIKit"))
        .navigationBarTitleDisplayMode(.inline)
        .themedScreenBackground(themeID)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Apply")) { Task { await model.apply() } }
                    .fontWeight(.semibold)
                    .disabled(model.busy)
            }
        }
        .task { model.loadApps(); await model.reload() }
        .overlay { if model.busy { BusyOverlay(title: L("Applying\u{2026}"), log: []) } }
        .sheet(isPresented: $showPicker) {
            UIKitAppPicker(apps: model.apps) { bid in
                model.bundleID = bid
                showPicker = false
                Task { await model.reload() }
            }
        }
        .alert(L("UIKit"), isPresented: Binding(
            get: { model.alert != nil }, set: { if !$0 { model.alert = nil } }
        )) {
            Button(L("OK")) { model.alert = nil }
        } message: {
            Text(model.alert ?? "")
        }
    }
}

struct UIKitAppPicker: View {
    let apps: [AppCatalog.Entry]
    let onPick: (String) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var filtered: [AppCatalog.Entry] {
        guard !query.isEmpty else { return apps }
        return apps.filter {
            $0.bundleID.localizedCaseInsensitiveContains(query)
            || $0.name.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section(L("System")) {
                    Button { onPick("com.apple.Preferences") } label: {
                        Label("com.apple.Preferences", systemImage: "gearshape")
                    }
                }
                Section(L("Installed apps")) {
                    ForEach(filtered, id: \.bundleID) { a in
                        Button { onPick(a.bundleID) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(a.name.isEmpty ? a.bundleID : a.name)
                                Text(verbatim: a.bundleID).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: L("Search apps"))
            .navigationTitle(L("Choose app"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Cancel")) { dismiss() }
                }
            }
        }
    }
}
