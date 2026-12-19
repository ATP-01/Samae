// SPDX-License-Identifier: GPL-3.0-only
//
//  Brand.swift
//  App name, links and the L() localization helper.
//

import Foundation
import Combine

/// Looks each string up in the language the user picked. Keys are the English
/// source strings; translations live in <lang>.lproj/Localizable.strings and a
/// missing key falls back to the English source.
func L(_ key: String) -> String { LocalizationManager.shared.string(key) }

/// In-app language override that also works under LiveContainer, where writing
/// `AppleLanguages` has no effect (the guest process doesn't drive CFBundle's
/// main-bundle localization at launch). Instead of relying on the launch
/// language, `L()` reads each string straight from the selected `<code>.lproj`
/// bundle, so the choice persists, applies on the next launch, and — via the
/// published `code` — live. An empty code follows the system language.
final class LocalizationManager: ObservableObject {
    static let shared = LocalizationManager()
    static let key = "Samae.language"

    @Published private(set) var code: String
    private var bundle: Bundle?

    private init() {
        code = UserDefaults.standard.string(forKey: Self.key) ?? ""
        bundle = Self.resolveBundle(for: code)
    }

    /// The `.lproj` bundle for a language code, falling back from a regional
    /// code (en-US) to its base (en). Nil means use the main bundle (system).
    private static func resolveBundle(for code: String) -> Bundle? {
        guard !code.isEmpty else { return nil }
        var candidates = [code]
        if let dash = code.firstIndex(of: "-") { candidates.append(String(code[..<dash])) }
        for c in candidates {
            if let path = Bundle.main.path(forResource: c, ofType: "lproj"),
               let b = Bundle(path: path) { return b }
        }
        return nil
    }

    func setLanguage(_ code: String) {
        if code.isEmpty { UserDefaults.standard.removeObject(forKey: Self.key) }
        else { UserDefaults.standard.set(code, forKey: Self.key) }
        bundle = Self.resolveBundle(for: code)
        self.code = code
    }

    func string(_ key: String) -> String {
        (bundle ?? Bundle.main).localizedString(forKey: key, value: key, table: nil)
    }
}

enum Brand {
    static let name = "Samae"
    static let developer = "Mikasa-san"
    static let github = URL(string: "https://github.com/Mikasa-san/Samae")!
    static let issues = URL(string: "https://github.com/Mikasa-san/Samae/issues")!
    static let discord = URL(string: "https://discord.gg/RXvDMtuXsD")!
    static let paypal = URL(string: "https://www.paypal.me/hitoris")!
    static let releases = URL(string: "https://github.com/Mikasa-san/Samae/releases")!
    static let latestReleaseAPI = URL(string: "https://api.github.com/repos/Mikasa-san/Samae/releases/latest")!

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
    }
    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    /// Upstream compatibility string, kept in one place.
    static let osRange = "iOS 26.0 – 27.3 RC"
}
