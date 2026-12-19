// SPDX-License-Identifier: GPL-3.0-only
//
//  AppSoundsStore.swift
//  Lists every audio file an installed user app ships in its bundle and lets
//  the user replace any of them with their own file. Uses Samae's own access:
//  AppCatalog for the apps, Hotd0g for sandbox-escaped I/O.
//

import Foundation
import AVFAudio

// MARK: - Model

struct AppSoundApp: Identifiable, Hashable {
    let bundleID: String
    let name: String
    let containerUUID: String?
    var id: String { bundleID }
}

struct AppSoundFile: Identifiable, Hashable {
    let path: String
    let relativePath: String
    let fileName: String
    let fileExtension: String
    let bytes: Int64
    var id: String { path }
}

enum AppSoundsError: LocalizedError {
    case noBundle
    case notAudio
    case tooLarge
    case accessDenied
    case notFound

    var errorDescription: String? {
        switch self {
        case .noBundle: return L("The app's bundle could not be located.")
        case .notAudio: return L("That file is not a supported audio format.")
        case .tooLarge: return L("That audio file is too large.")
        case .accessDenied: return L("The device container could not be reached.")
        case .notFound: return L("That audio file no longer exists.")
        }
    }
}

// MARK: - Store

enum AppSoundsStore {

    static let audioExtensions: Set<String> = ["caf", "aif", "aiff", "m4a", "m4r", "wav", "mp3", "aac"]

    private static let maxAudioBytes = 16 * 1024 * 1024

    private static var backupRoot: URL {
        let base = try? FileManager.default.url(for: .applicationSupportDirectory,
                                                in: .userDomainMask, appropriateFor: nil, create: true)
        let folder = (base ?? URL(fileURLWithPath: NSTemporaryDirectory()))
            .appendingPathComponent("Samae/AppSounds", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    // MARK: - Discovery

    /// Every installed user app, sorted by name. The bundle path is resolved
    /// lazily at scan time (see `ContainerLookup`).
    static func applications() -> [AppSoundApp] {
        AppCatalog.entries()
            .filter { !$0.bundleID.isEmpty && $0.bundleID.contains(".") && !$0.bundleID.hasPrefix("com.apple.") }
            .map {
                AppSoundApp(bundleID: $0.bundleID,
                            name: $0.name.isEmpty ? $0.bundleID : $0.name,
                            containerUUID: $0.containerUUID)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Replaceable sounds live in the app's writable DATA container and in any
    /// App Group containers it shares — the directories iOS apps use for custom
    /// notification tones — never in the code-signed, read-only app bundle.
    /// Mirrors the GestaltX layout.
    private static let soundDirectories = ["Library/Sounds", "Library/Sound", "Sounds", "Sound"]

    // MARK: - Scanning audio

    /// Returns the replaceable sound files for an app: the `Library/Sounds`,
    /// `Library/Sound`, `Sounds` and `Sound` folders (one level each) in its own
    /// data container and in every App Group container it is entitled to.
    /// Container resolution is shared with the Cleaner via `ContainerLookup`.
    /// The bundle itself is code-signed and read-only, so it is never scanned or
    /// written. Most apps ship no custom sounds, so an empty result is normal.
    static func scan(_ app: AppSoundApp) throws -> [AppSoundFile] {
        let dataContainer = ContainerLookup.dataContainer(forApp: app.bundleID)
        let groups = ContainerLookup.appGroupContainers(forApp: app.bundleID, hintUUID: app.containerUUID)
        guard dataContainer != nil || !groups.isEmpty else { throw AppSoundsError.accessDenied }
        var out: [AppSoundFile] = []
        if let dataContainer { out += soundFiles(inContainer: dataContainer, groupLabel: nil) }
        for group in groups { out += soundFiles(inContainer: group.path, groupLabel: group.group) }
        return out.sorted { $0.relativePath < $1.relativePath }
    }

    /// Lists audio files in one container's sound folders. `groupLabel`, when
    /// set, prefixes the relative path so App Group sounds are distinguishable
    /// from the app's own in the UI; the absolute `path` still drives
    /// replace/restore, so either location works unchanged.
    private static func soundFiles(inContainer container: String, groupLabel: String?) -> [AppSoundFile] {
        let fm = FileManager.default
        var out: [AppSoundFile] = []
        for rel in soundDirectories {
            let dir = container + "/" + rel
            try? Hotd0g.grant(dir)
            guard let names = try? fm.contentsOfDirectory(atPath: dir) else { continue }
            for name in names where !name.hasPrefix(".") {
                let ext = (name as NSString).pathExtension.lowercased()
                guard audioExtensions.contains(ext) else { continue }
                let full = dir + "/" + name
                var st = stat()
                guard lstat(full, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG, st.st_size > 0 else { continue }
                let relativePath = (groupLabel.map { $0 + "/" } ?? "") + rel + "/" + name
                out.append(AppSoundFile(path: full,
                                        relativePath: relativePath,
                                        fileName: name,
                                        fileExtension: ext,
                                        bytes: Int64(st.st_size)))
            }
        }
        return out
    }

    // MARK: - Replace

    /// Writes the bytes at `source` over the audio file at `file.path`.
    /// Enforces file-size and codec checks, and keeps a one-time backup of
    /// the original under Samae's app support.
    static func replace(_ file: AppSoundFile, with source: URL, in app: AppSoundApp) throws {
        let data = try Data(contentsOf: source)
        try replace(file, withData: data, in: app)
    }

    /// Bytes-based variant for files already loaded into memory (picker, etc.).
    static func replace(_ file: AppSoundFile, withData data: Data, in app: AppSoundApp) throws {
        guard data.count <= maxAudioBytes else { throw AppSoundsError.tooLarge }
        guard looksLikeAudio(data: data) else { throw AppSoundsError.notAudio }
        try backupIfNeeded(file: file, bundleID: app.bundleID)
        try Hotd0g.write(file.path, data)
    }

    /// Writes the backup bytes back to the bundle, when a backup exists.
    static func restore(_ file: AppSoundFile, in app: AppSoundApp) throws {
        let url = backupURL(for: file, bundleID: app.bundleID)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        let data = try Data(contentsOf: url)
        try Hotd0g.write(file.path, data)
    }

    static func hasBackup(for file: AppSoundFile, in app: AppSoundApp) -> Bool {
        FileManager.default.fileExists(atPath: backupURL(for: file, bundleID: app.bundleID).path)
    }

    static func clearBackup(for file: AppSoundFile, in app: AppSoundApp) {
        try? FileManager.default.removeItem(at: backupURL(for: file, bundleID: app.bundleID))
    }

    // MARK: - Backups

    private static func backupURL(for file: AppSoundFile, bundleID: String) -> URL {
        let folder = backupRoot.appendingPathComponent(bundleID, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let key = pathHash(file.path) + "_" + file.fileName
        return folder.appendingPathComponent(key)
    }

    private static func backupIfNeeded(file: AppSoundFile, bundleID: String) throws {
        let url = backupURL(for: file, bundleID: bundleID)
        if FileManager.default.fileExists(atPath: url.path) { return }
        guard let original = try Hotd0g.readOptional(file.path) else { return }
        try original.write(to: url, options: .atomic)
    }

    private static func pathHash(_ s: String) -> String {
        var hash: UInt64 = 1469598103934665603
        for b in s.utf8 { hash = (hash ^ UInt64(b)) &* 1099511628211 }
        return String(hash, radix: 16)
    }

    // MARK: - Audio sniffing

    /// Quick magic-byte check so we don't let the user overwrite an app's .caf
    /// with random data. Permissive on purpose; AVFAudio decoding at play time
    /// is the final arbiter.
    private static func looksLikeAudio(data: Data) -> Bool {
        guard data.count >= 12 else { return false }
        let b0 = data[0], b1 = data[1], b2 = data[2], b3 = data[3]
        // RIFF (wav)
        if b0 == 0x52, b1 == 0x49, b2 == 0x46, b3 == 0x46 { return true }
        // FORM (aif/aiff)
        if b0 == 0x46, b1 == 0x4F, b2 == 0x52, b3 == 0x4D { return true }
        // caff (caf)
        if b0 == 0x63, b1 == 0x61, b2 == 0x66, b3 == 0x66 { return true }
        // ID3 (mp3)
        if b0 == 0x49, b1 == 0x44, b2 == 0x33 { return true }
        // MPEG frame sync (mp3)
        if b0 == 0xFF, (b1 & 0xE0) == 0xE0 { return true }
        // ftyp (m4a/m4r)
        if data.count >= 12 {
            let t4 = data[4], t5 = data[5], t6 = data[6], t7 = data[7]
            if t4 == 0x66, t5 == 0x74, t6 == 0x79, t7 == 0x70 { return true }
        }
        // ADTS AAC
        if b0 == 0xFF, (b1 & 0xF6) == 0xF0 { return true }
        return false
    }
}

// MARK: - Playback

/// Simple AVAudioPlayer wrapper so views can preview a bundle sound or a
/// user's picked file before replacing.
final class AppSoundPreviewPlayer: ObservableObject {
    @Published private(set) var playingPath: String?
    private var player: AVAudioPlayer?

    func toggle(path: String, data: Data) {
        if playingPath == path { stop(); return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            player = try AVAudioPlayer(data: data)
            player?.prepareToPlay()
            player?.play()
            playingPath = path
        } catch {
            playingPath = nil
            player = nil
        }
    }

    func stop() {
        player?.stop()
        player = nil
        playingPath = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
