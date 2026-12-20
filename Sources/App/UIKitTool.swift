// SPDX-License-Identifier: GPL-3.0-only
//
//  UIKitTool.swift
//  Writes private UIKit preference keys into a chosen preference domain —
//  .GlobalPreferences (all apps), a system app such as com.apple.Preferences,
//  or a user app's own container — through hotd0g. Experimental.
//

import SwiftUI
import Foundation

/// A UIKit default can be a plain boolean toggle or an integer-valued key
/// (e.g. BarAppearanceVersion is a version number, not a bool).
enum UIKitValueKind {
    case bool
    case integer(range: ClosedRange<Int>, defaultValue: Int)
}

struct UIKitKey: Identifiable {
    let key: String
    let title: String
    let detail: String
    var kind: UIKitValueKind = .bool
    var isInteger: Bool { if case .integer = kind { return true }; return false }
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
                 detail: "Sets the UIKit bar appearance version number for the selected app (integer, not a switch).",
                 kind: .integer(range: 0...8, defaultValue: 1)),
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

        // Re-merge the desired changes onto whatever is currently on disk and
        // encode the result. Re-reading each round matters because cfprefsd may
        // have rewritten the file with its cached (old) copy between rounds.
        //
        // Data-loss guard: readOptional returns nil ONLY when the file is absent
        // (ENOENT); a real read error throws. So we never silently fall back to
        // an empty dict — if a file exists but we cannot parse it, we refuse to
        // write rather than wipe every existing key and leave only ours. This is
        // what previously made the plist "empty with just the key".
        func mergedData() throws -> Data {
            var dict: [String: Any] = [:]
            if let data = try Hotd0g.readOptional(path), !data.isEmpty {
                // A 0-byte file (e.g. one a previous build truncated) is treated
                // as fresh below. A non-empty file that we cannot parse is real
                // data we must not clobber — abort instead of wiping it.
                guard let obj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
                      let d = obj as? [String: Any] else {
                    throw Hotd0gError.io("existing preferences at \(path) are unreadable — not overwriting")
                }
                dict = d                    // keep every existing key; only touch ours
            }
            // else: file absent or empty → a new minimal plist is correct.
            for (k, v) in set { dict[k] = v }
            for k in remove { dict.removeValue(forKey: k) }
            return try PropertyListSerialization.data(fromPropertyList: dict, format: .binary, options: 0)
        }

        // cfprefsd caches shared domains (.GlobalPreferences, com.apple.Preferences,
        // any running app) in RAM and re-flushes its old copy over a direct
        // on-disk edit within a second or two — so a single write often gets
        // reverted before the UI can even read it back (which is what produced
        // the "couldn't verify" alert). Re-assert the same change several rounds
        // so our bytes are the ones on disk; a restart/respring then loads them.
        // Grant the broad Library root (not the narrow Preferences dir, which the
        // system denies) and write atomically through Foundation — exactly the
        // path PlistStore uses successfully. Atomic = temp-file-then-rename, so a
        // failed write can never leave the plist truncated/empty.
        let url = URL(fileURLWithPath: path)
        var landed = false
        for round in 0..<6 {
            let out = try mergedData()
            try out.write(to: url, options: .atomic)
            // Reading our own just-written file back is authoritative: if it
            // matches, the write reached disk this round.
            if let back = (try? Hotd0g.readOptional(path)) ?? nil, back == out { landed = true }
            if round == 0 { log("wrote +\(set.count)/-\(remove.count) key(s) to \(path)") }
            Thread.sleep(forTimeInterval: 0.35)
        }
        log("re-asserted \(set.count + remove.count) key(s) in \(path) over several rounds to beat cfprefsd")
        return landed
    }
}

@MainActor
final class UIKitDefaultsModel: ObservableObject {
    @Published var bundleID = ""        // "" == .GlobalPreferences
    @Published var enabled: [String: Bool] = [:]
    @Published var ints: [String: Int] = [:]
    @Published var busy = false
    @Published var alert: String?
    @Published var apps: [AppCatalog.Entry] = []
    private var loaded: [String: Bool] = [:]
    private var loadedInts: [String: Int] = [:]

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
        var iv: [String: Int] = [:]
        for k in UIKitCatalog.keys {
            en[k.key] = dict[k.key] != nil
            if case .integer(_, let def) = k.kind {
                iv[k.key] = (dict[k.key] as? NSNumber)?.intValue ?? def
            }
        }
        enabled = en
        loaded = en
        ints = iv
        loadedInts = iv
    }

    func apply() async {
        guard !busy else { return }
        busy = true
        let bid = bundleID, en = enabled, base = loaded
        let iv = ints, baseIv = loadedInts
        let result: Result<Bool, Error> = await Task.detached(priority: .userInitiated) {
            do {
                var set: [String: Any] = [:]
                var remove: Set<String> = []
                for k in UIKitCatalog.keys {
                    let want = en[k.key] == true
                    let was = base[k.key] == true
                    switch k.kind {
                    case .bool:
                        // Write a real boolean (kCFBoolean), not an integer.
                        if want && !was { set[k.key] = true }
                        else if !want && was { remove.insert(k.key) }
                    case .integer(let range, let def):
                        if want {
                            let v = min(max(iv[k.key] ?? def, range.lowerBound), range.upperBound)
                            // Write when newly enabled, or when the number changed.
                            if !was || baseIv[k.key] != v { set[k.key] = NSNumber(value: v) }
                        } else if was {
                            remove.insert(k.key)
                        }
                    }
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
                    VStack(alignment: .leading, spacing: 6) {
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
                        if case .integer(let range, let def) = k.kind, model.enabled[k.key] == true {
                            Stepper(value: Binding(
                                get: { model.ints[k.key] ?? def },
                                set: { model.ints[k.key] = $0 }
                            ), in: range) {
                                Text(String(format: L("Value: %d"), Int32(model.ints[k.key] ?? def)))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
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

/// Curated Apple/system apps. The LaunchServices store Samae reads only lists
/// user (App Store) apps — built-in Apple apps have no SerializedPlaceholder.ipa
/// under /var/containers/Bundle/Application, so they never appear there. They are
/// provided here instead; the free-text field still accepts any other bundle ID.
enum AppleSystemApps {
    /// (bundleID, display name), shown in curated order (Settings first).
    static let all: [(id: String, name: String)] = [
        ("com.apple.Preferences", "Settings"),
        ("com.apple.mobilephone", "Phone"),
        ("com.apple.MobileSMS", "Messages"),
        ("com.apple.mobilemail", "Mail"),
        ("com.apple.mobilesafari", "Safari"),
        ("com.apple.camera", "Camera"),
        ("com.apple.mobileslideshow", "Photos"),
        ("com.apple.Maps", "Maps"),
        ("com.apple.mobilecal", "Calendar"),
        ("com.apple.mobilenotes", "Notes"),
        ("com.apple.reminders", "Reminders"),
        ("com.apple.mobiletimer", "Clock"),
        ("com.apple.weather", "Weather"),
        ("com.apple.stocks", "Stocks"),
        ("com.apple.calculator", "Calculator"),
        ("com.apple.compass", "Compass"),
        ("com.apple.measure", "Measure"),
        ("com.apple.VoiceMemos", "Voice Memos"),
        ("com.apple.Health", "Health"),
        ("com.apple.Home", "Home"),
        ("com.apple.Fitness", "Fitness"),
        ("com.apple.Bridge", "Watch"),
        ("com.apple.news", "News"),
        ("com.apple.podcasts", "Podcasts"),
        ("com.apple.Music", "Music"),
        ("com.apple.tv", "TV"),
        ("com.apple.iBooks", "Books"),
        ("com.apple.AppStore", "App Store"),
        ("com.apple.MobileStore", "iTunes Store"),
        ("com.apple.freeform", "Freeform"),
        ("com.apple.shortcuts", "Shortcuts"),
        ("com.apple.findmy", "Find My"),
        ("com.apple.Passbook", "Wallet"),
        ("com.apple.DocumentsApp", "Files"),
        ("com.apple.facetime", "FaceTime"),
        ("com.apple.translate", "Translate"),
        ("com.apple.tips", "Tips"),
        ("com.apple.Magnifier", "Magnifier"),
        ("com.apple.mobileaddressbook", "Contacts"),
        ("com.apple.Passwords", "Passwords"),
        ("com.apple.Journal", "Journal"),
        ("com.apple.appleseed.FeedbackAssistant", "Feedback Assistant"),
        ("com.apple.TapToRadar", "TapToRadar"),
        ("com.apple.wifi.app", "Wi-Fi Diagnostics"),
    ]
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

    private var filteredSystem: [(id: String, name: String)] {
        guard !query.isEmpty else { return AppleSystemApps.all }
        return AppleSystemApps.all.filter {
            $0.id.localizedCaseInsensitiveContains(query)
            || $0.name.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section(L("System")) {
                    ForEach(filteredSystem, id: \.id) { a in
                        Button { onPick(a.id) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: a.name)
                                Text(verbatim: a.id).font(.caption).foregroundStyle(.secondary)
                            }
                        }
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
