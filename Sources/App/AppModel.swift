// SPDX-License-Identifier: GPL-3.0-only
//
//  AppModel.swift
//

import Foundation
import SwiftUI
import UIKit

final class LineCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    private let tag: String

    init(tag: String = "samae") { self.tag = tag }

    func add(_ line: String) {
        lock.lock(); lines.append(line); lock.unlock()
        NSLog("[Samae] %@", line)
        SamaeLog.shared.append("[\(tag)] \(line)")
    }

    var snapshot: [String] {
        lock.lock(); defer { lock.unlock() }
        return lines
    }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var cards: [WalletCard] = []
    @Published var backups: [BackupEntry] = []
    @Published var errorText: String?
    @Published var alertMessage: String?
    @Published var log: [String] = []
    @Published var busy = false
    @Published var busyTitle = ""
    @Published var diagnostics = ""
    @Published var isRespringing = false
    /// True when no carrier folder has been chosen yet (blobswap route).
    @Published var needsCarrier = false
    @Published var carrierPath: String?
    @Published var accessTestResult: String?
    @Published var carrierError: String?

    /// Present the WebKit-based NeoSpring respring (ported from GestaltX).
    func respring() {
        guard !isRespringing else { return }
        SamaeLog.shared.append("[springboard] respring requested (NeoSpring)")
        isRespringing = true
    }

    var cardsRoot: String? { CardStore.shared.cardsRoot }
    var accessMethod: String { CardStore.shared.accessMethod }
    var hasCarrier: Bool { carrierPath != nil }
    /// Whether file access actually works now — a carrier, an imported token, or
    /// an unsandboxed build all count, so the Access row can show "connected".
    var accessReady: Bool {
        carrierPath != nil || Hotd0g.isUnsandboxed || Hotd0g.hasBroadToken || Hotd0g.carrierHasFpid
    }
    var carrierDetail: String {
        if Hotd0g.isUnsandboxed { return L("Full access — no sandbox") }
        if Hotd0g.hasBroadToken { return L("Connected via sandbox token") }
        if let carrierPath { return carrierPath }
        if Hotd0g.carrierHasFpid { return L("Connected automatically") }
        if MCMExploit.isActive { return L("MCM token active for MobileGestalt only") }
        return L("Pick any folder under On My iPhone")
    }

    func bootstrap() async {
        guard cards.isEmpty else { return }
        Hotd0g.installLogger()
        SamaeLog.shared.append("[app] Samae \(Brand.version) (\(Brand.build)) · iOS \(UIDevice.current.systemVersion) · \(UIDevice.current.model)")
        SamaeLog.shared.append("[app] signing: " + Hotd0g.signingSummary())
        // MCM class-7 escape: mint a process-wide token for the MobileGestalt
        // cache before the blobswap carrier is needed. Tokens die with the
        // process, so this runs on every launch.
        let mcmToken = await Task.detached(priority: .userInitiated) {
            MCMExploit.acquireAutoToken()
        }.value
        SamaeLog.shared.append("[access] MCM class-7: \(MCMExploit.statusDetail)")
        if mcmToken {
            SamaeLog.shared.append("[access] MCM token active for \(MCMExploit.defaultTarget)")
        }
        carrierPath = Hotd0g.restoreCarrier()
        if carrierPath == nil {
            let found = await Task.detached { Hotd0g.autoDiscoverCarrier() }.value
            if found, Hotd0g.carrierHasFpid {
                carrierPath = Hotd0g.restoreCarrier() ?? L("Automatic (On My iPhone)")
            }
        }
        needsCarrier = carrierPath == nil && !Hotd0g.isUnsandboxed && !Hotd0g.hasBroadToken
        SamaeLog.shared.append("[access] carrier status: \(Hotd0g.carrierStatus())")
        if let carrierPath = carrierPath {
            SamaeLog.shared.append("[access] carrier folder: \(carrierPath)")
        } else {
            SamaeLog.shared.append("[access] no carrier folder yet; choose one under On My iPhone")
        }
        if Hotd0g.bundleMismatch() {
            let appID = Hotd0g.signingAppIdentifier
            let bundleID = Bundle.main.bundleIdentifier ?? "?"
            SamaeLog.shared.append("[app] the signature application-identifier \(appID) does not match bundle \(bundleID); siriactionsd will refuse XPC (4097)")
            alertMessage = L("This build's signature uses application-identifier ") + appID
                + L(", but the bundle ID is ") + bundleID
                + L(". The helper service refuses that mismatch (4097). Re-sign with a provisioning profile whose App ID matches the bundle ID (or a wildcard). The MCM token only covers MCM container paths such as the MobileGestalt cache; Library tools need the matching signature.")
        }
        await rescan(showSpinner: cards.isEmpty)
        await runSelfTestIfNeeded()
        await runSamaeSelfTestIfNeeded()
        if ProcessInfo.processInfo.environment["FACET_RESPRING"] != nil {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            respring()
        }
    }

    /// Persists the folder the user picked under "On My iPhone" and activates
    /// blobswap's carrier route for every later grant.
    func setCarrier(_ url: URL) {
        do {
            carrierPath = try Hotd0g.saveCarrier(url)
            needsCarrier = false
            carrierError = nil
            SamaeLog.shared.append("[access] carrier folder: \(carrierPath ?? "?")")
            SamaeLog.shared.append("[access] carrier status: \(Hotd0g.carrierStatus())")
        } catch {
            needsCarrier = true
            carrierError = L("The carrier folder could not be saved: ") + error.localizedDescription
            SamaeLog.shared.append("[access] carrier failed: \(error.localizedDescription)")
        }
    }

    /// Grants a few representative paths and reports each stage. Runs off the
    /// main thread because the shim blocks on XPC replies.
    func testAccess() {
        Task.detached(priority: .userInitiated) {
            func badge(_ ok: Bool) -> String { ok ? "\u{2705}" : "\u{274C}" }
            var sections: [String] = []

            // --- Signing & process context ---
            let signing = Hotd0g.signingSummary()
            sections.append("\u{1F527} " + L("Signing"))
            sections.append("   " + signing)

            // --- Carrier (blobswap) ---
            let carrier = Hotd0g.carrierStatus()
            let carrierSet = (carrier["set"] as? NSNumber)?.boolValue ?? false
            let hasFpid = Hotd0g.carrierHasFpid
            sections.append("")
            sections.append("\u{1F4C1} " + L("Carrier (blobswap)"))
            sections.append("   " + badge(carrierSet) + " " + L("Bookmark saved"))
            sections.append("   " + badge(hasFpid) + " " + L("FileProvider identifier present"))

            // --- MCM (class-7 token) ---
            let mcmActive = MCMExploit.isActive
            let mcmDetail = MCMExploit.statusDetail
            sections.append("")
            sections.append("\u{1F511} " + L("MCM class-7 token"))
            sections.append("   " + badge(mcmActive) + " " + L("Token minted and consumed"))
            if !mcmDetail.isEmpty { sections.append("   " + mcmDetail) }

            // --- App Group ---
            let hasGroup = Hotd0g.hasAppGroup
            let groupID = Hotd0g.appGroupIdentifier ?? "-"
            sections.append("")
            sections.append("\u{1F4E6} " + L("App Group"))
            sections.append("   " + badge(hasGroup) + " " + groupID)

            // --- XPC connect ---
            let connected = Hotd0g.connect()
            sections.append("")
            sections.append("\u{1F517} " + L("XPC connect"))
            sections.append("   " + badge(connected) + " " + (connected ? L("Ready") : L("Refused")))

            // --- Representative path grants ---
            sections.append("")
            sections.append("\u{1F4C2} " + L("Representative paths"))
            for path in ["/private/var/mobile/Library",
                         "/private/var/mobile/Library/FrontBoard",
                         "/private/var/mobile/Containers/Data/Application"] {
                let short = (path as NSString).lastPathComponent
                do {
                    try Hotd0g.grant(path)
                    let readable = FileManager.default.isReadableFile(atPath: path)
                    sections.append("   " + badge(readable) + " " + short + "  (" + path + ")")
                } catch {
                    sections.append("   \u{274C} " + short + "  \u{2014}  " + error.localizedDescription)
                }
            }

            // --- MobileGestalt cache read ---
            sections.append("")
            sections.append("\u{1F4BE} " + L("MobileGestalt cache"))
            if let data = MCMExploit.readMobileGestalt() {
                let kb = String(format: "%.1f KB", Double(data.count) / 1024.0)
                sections.append("   \u{2705} " + String(format: L("Readable (%@)"), kb))
            } else {
                sections.append("   \u{274C} " + L("Unreadable"))
            }

            let text = sections.joined(separator: "\n")
            NSLog("[Samae] access-test\n%@", text)
            await MainActor.run { self.accessTestResult = text }
        }
    }

    /// 命令行自检：-e '{"FACET_SELFTEST":"statusbar"}'。
    /// statusbar / tone / all 打印对应通道诊断。
    private func runSamaeSelfTestIfNeeded() async {
        let env = ProcessInfo.processInfo.environment
        guard let mode = env["FACET_SELFTEST"], !mode.isEmpty else { return }
        NSLog("[Samae] selftest mode=%@", mode)

        if mode == "statusbar" || mode == "all" {
            let diag: String = await Task.detached { StatusBarStore.shared.diagnostics() }.value
            NSLog("[Samae] statusBar diagnostics:\n%@", diag)
            SamaeLog.shared.append("[selftest] statusbar:\n\(diag)")
        }
        if mode == "statuswrite" {
            var cfg = StatusBarConfig()
            cfg.carrierOn = true
            cfg.carrier = "FACET"
            cfg.batteryOn = true
            cfg.battery = 42
            let result: String = await Task.detached(priority: .userInitiated) {
                do {
                    try StatusBarStore.shared.apply(cfg) { NSLog("[Samae] %@", $0) }
                    return "ok"
                } catch {
                    return "failed: \(error.localizedDescription)"
                }
            }.value
            NSLog("[Samae] statuswrite %@", result)
            SamaeLog.shared.append("[selftest] statuswrite \(result)")
        }
        if mode == "statusread" {
            let desc: String = await Task.detached(priority: .userInitiated) {
                let classic = "/private/var/mobile/Library/SpringBoard/statusBarOverrides"
                var parts: [String] = []
                if let data = (try? Hotd0g.readOptional(classic)) ?? nil {
                    parts.append("classic=\(SamaeStatusBarDescribe(data))")
                } else {
                    parts.append("classic=absent")
                }
                if let archive = (try? Hotd0g.readOptional(StatusBarArchive.path)) ?? nil {
                    try? archive.write(to: URL(fileURLWithPath: NSHomeDirectory() + "/Documents/StatusBarOverrides.archive"))
                    let names = StatusBarArchive.carrierNames(from: archive)
                    let utf8 = archive.range(of: Data("FACET".utf8)) != nil
                    let utf16le = archive.range(of: Data([0x46,0x00,0x41,0x00,0x43,0x00,0x45,0x00,0x54,0x00])) != nil
                    let utf16be = archive.range(of: Data([0x00,0x46,0x00,0x41,0x00,0x43,0x00,0x45,0x00,0x54])) != nil
                    let head = archive.prefix(8).map { String(format: "%02x", $0) }.joined()
                    parts.append("archive=\(archive.count)B carrier=\(names?.primary ?? "-")/\(names?.secondary ?? "-") samae=\(utf8 || utf16le || utf16be) head=\(head)")
                } else {
                    parts.append("archive=absent")
                }
                return parts.joined(separator: " | ")
            }.value
            NSLog("[Samae] statusread %@", desc)
            SamaeLog.shared.append("[selftest] statusread \(desc)")
        }
        if mode == "statusrestore" {
            let result: String = await Task.detached(priority: .userInitiated) {
                do {
                    try StatusBarStore.shared.restore { NSLog("[Samae] %@", $0) }
                    let cfg = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
                        .appendingPathComponent("Samae/statusBar-config.json")
                    try? FileManager.default.removeItem(at: cfg)
                    return "restored"
                } catch {
                    return "failed: \(error.localizedDescription)"
                }
            }.value
            NSLog("[Samae] statusrestore %@", result)
            SamaeLog.shared.append("[selftest] statusrestore \(result)")
        }
        if mode == "statusbars" {
            let bars = Int(env["FACET_BARS"] ?? "4") ?? 4
            let result: String = await Task.detached(priority: .userInitiated) {
                guard let data = StatusBarArchive.data(primaryCarrier: "FACET",
                                                       secondaryCarrier: nil,
                                                       primaryBars: bars,
                                                       secondaryBars: nil) else {
                    return "build failed"
                }
                do {
                    try Hotd0g.writeCreating(StatusBarArchive.path, data)
                    let readback = (try? Hotd0g.readOptional(StatusBarArchive.path)) ?? nil
                    return "wrote bars=\(bars) \(data.count)B readback=\(readback?.count ?? 0)B"
                } catch {
                    return "failed: \(error.localizedDescription)"
                }
            }.value
            NSLog("[Samae] statusbars %@", result)
            SamaeLog.shared.append("[selftest] statusbars \(result)")
        }
        if mode == "statuscopy" {
            let result: String = await Task.detached(priority: .userInitiated) {
                let src = URL(fileURLWithPath: NSHomeDirectory() + "/Documents/test.archive")
                guard let data = try? Data(contentsOf: src) else { return "no test.archive" }
                do {
                    try Hotd0g.writeCreating(StatusBarArchive.path, data)
                    let readback = (try? Hotd0g.readOptional(StatusBarArchive.path)) ?? nil
                    return "copied \(data.count)B readback=\(readback?.count ?? 0)B"
                } catch {
                    return "failed: \(error.localizedDescription)"
                }
            }.value
            NSLog("[Samae] statuscopy %@", result)
            SamaeLog.shared.append("[selftest] statuscopy \(result)")
        }
        if mode == "tone" || mode == "all" {
            let diag: String = await Task.detached { ToneStore.shared.diagnostics() }.value
            NSLog("[Samae] tone diagnostics:\n%@", diag)
        }
        if mode == "all" {
            let diag: String = await Task.detached { CardStore.shared.diagnostics() }.value
            NSLog("[Samae] card diagnostics:\n%@", diag)
        }
    }

    /// 命令行自检：-e '{"CARDFACE_SELFTEST":"apply"}' 启动后直接把测试图写进一张卡，
    /// 方便用 devicectl --console 做无人值守验证；"restore" 则还原最近一次备份。
    private func runSelfTestIfNeeded() async {
        let env = ProcessInfo.processInfo.environment
        guard let mode = env["CARDFACE_SELFTEST"], !mode.isEmpty else { return }
        NSLog("[CardFace] selftest mode=%@", mode)
        guard let root = CardStore.shared.cardsRoot else {
            NSLog("[CardFace] selftest: no cards root")
            return
        }
        let wanted = env["CARDFACE_CARD"] ?? ""
        var card = cards.first { !wanted.isEmpty && $0.id.localizedCaseInsensitiveContains(wanted) }
        if card == nil {
            card = cards.first { $0.artworkHash != "-" && !$0.organization.contains("Apple") }
        }
        if card == nil { card = cards.first }
        guard let target = card else {
            NSLog("[CardFace] selftest: no cards")
            return
        }
        let dir = root + "/" + target.id + ".pkpass"
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).sorted()
        NSLog("[CardFace] selftest card=%@ org=%@ files=%@", target.id, target.organization,
              names.joined(separator: ","))

        if mode == "restore" {
            if let backup = backups.first(where: { $0.cardID == target.id }) {
                await restore(backup)
                NSLog("[CardFace] selftest restored %@", backup.id)
            } else {
                NSLog("[CardFace] selftest: no backup for %@", target.id)
            }
            return
        }

        let image = Skins.testImage(label: "SELFTEST \(target.id.prefix(8))")
        guard let png = Skins.png(from: Skins.normalize(image), size: Skins.cardSize) else {
            NSLog("[CardFace] selftest: png failed")
            return
        }
        await apply(pngData: png, to: target)
        NSLog("[CardFace] selftest done alert=%@", alertMessage ?? "-")
        let files = ((try? FileManager.default.contentsOfDirectory(atPath: dir)) ?? []).sorted()
        NSLog("[CardFace] selftest after files=%@", files.joined(separator: ","))
    }

    func rescan(showSpinner: Bool = true) async {
        if showSpinner { busy = true; busyTitle = L("Scanning Wallet…") }
        defer { busy = false }
        let store = CardStore.shared
        let result: Result<[WalletCard], Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try store.scan()) } catch { return .failure(error) }
        }.value
        switch result {
        case .success(let cards):
            self.cards = cards
            self.errorText = nil
            SamaeLog.shared.append("[wallet] scan: \(cards.count) cards via \(store.accessMethod)")
        case .failure(let error):
            self.errorText = error.localizedDescription
            SamaeLog.shared.append("[wallet] scan failed: \(error.localizedDescription)")
        }
        backups = await Task.detached { store.backups() }.value
    }

    func apply(pngData: Data, to card: WalletCard) async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Writing") + " \(card.displayName)…"
        log = []
        let collector = LineCollector(tag: "wallet")
        let store = CardStore.shared
        let result: Result<CardStore.ApplyResult, Error> = await Task.detached(priority: .userInitiated) {
            do {
                return .success(try store.apply(pngData: pngData, to: card, log: { collector.add($0) }))
            } catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success(let applied):
            alertMessage = String(format: L("Wrote %d files (sha256 %@…). Force-quit Wallet and reopen it to refresh the artwork."), applied.written, String(applied.artworkHash.prefix(12)))
        case .failure(let error):
            alertMessage = L("Failed: ") + error.localizedDescription
        }
        await rescan(showSpinner: false)
    }

    func restore(_ entry: BackupEntry) async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Restoring") + " \(entry.cardName)…"
        log = []
        let collector = LineCollector(tag: "backups")
        let store = CardStore.shared
        let result: Result<Int, Error> = await Task.detached(priority: .userInitiated) {
            do { return .success(try store.restore(backupID: entry.id, log: { collector.add($0) })) }
            catch {
                collector.add("❌ \(error.localizedDescription)")
                return .failure(error)
            }
        }.value
        busy = false
        log = collector.snapshot
        switch result {
        case .success(let count):
            alertMessage = String(format: L("Restored %d files. Force-quit Wallet and reopen it to apply."), count)
        case .failure(let error):
            alertMessage = L("Restore failed: ") + error.localizedDescription
        }
        await rescan(showSpinner: false)
    }

    func deleteBackup(_ entry: BackupEntry) {
        CardStore.shared.deleteBackup(backupID: entry.id)
        backups = CardStore.shared.backups()
    }

    func runDiagnostics() async {
        guard !busy else { return }
        busy = true
        busyTitle = L("Running diagnostics…")
        let text = await Task.detached(priority: .userInitiated) {
            CardStore.shared.diagnostics()
        }.value
        diagnostics = text
        busy = false
    }

}
