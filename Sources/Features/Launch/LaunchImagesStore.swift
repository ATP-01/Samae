// SPDX-License-Identifier: GPL-3.0-only
//
//  LaunchImagesStore.swift
//  Replaces an app's launch image — the static snapshot iOS shows while the app
//  starts. It lives in the app's data container at
//  Library/SplashBoard/Snapshots/<bundleID> - {DEFAULT GROUP}/ and is stored as
//  Apple's AAPL/KTX container or a plain PNG/JPEG. Uses Samae's own access:
//  AppCatalog for the app list, Hotd0g for sandbox-escaped reads and writes.
//

import Foundation
import UIKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

// MARK: - Model

struct LaunchImageApp: Identifiable, Hashable {
    let bundleID: String
    let name: String
    var id: String { bundleID }
}

struct LaunchImageSlot: Identifiable, Hashable {
    let path: String              // full absolute path to the launch image file
    let fileName: String          // last path component for display
    let width: Int                // pixel size of the original
    let height: Int
    let bytes: Int64
    var id: String { path }
}

enum LaunchImagesError: LocalizedError {
    case noImages, encodeFailed, tooLarge, notFound

    var errorDescription: String? {
        switch self {
        case .noImages:     return L("No launch images found. Open the app once, then come back here.")
        case .encodeFailed: return L("This image could not be used. Choose another image.")
        case .tooLarge:     return L("The image is too large to replace this launch snapshot.")
        case .notFound:     return L("That launch snapshot no longer exists.")
        }
    }
}

// MARK: - Store

enum LaunchImagesStore {

    private static let appDataRoot = "/private/var/mobile/Containers/Data/Application"
    private static let maxImageBytes = 24 * 1024 * 1024
    private static let imageExtensions: Set<String> = ["ktx", "png", "jpg", "jpeg"]

    private static var backupRoot: URL {
        let base = try? FileManager.default.url(for: .applicationSupportDirectory,
                                                in: .userDomainMask, appropriateFor: nil, create: true)
        let folder = (base ?? URL(fileURLWithPath: NSTemporaryDirectory()))
            .appendingPathComponent("Samae/LaunchImages", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    // MARK: - App discovery

    /// Every installed user app, sorted by display name.
    static func applications() -> [LaunchImageApp] {
        AppCatalog.entries()
            .filter { !$0.bundleID.isEmpty && $0.bundleID.contains(".") && !$0.bundleID.hasPrefix("com.apple.") }
            .map { LaunchImageApp(bundleID: $0.bundleID, name: $0.name.isEmpty ? $0.bundleID : $0.name) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    // MARK: - Launch image discovery

    /// The launch image files for an app: the files inside
    /// `Library/SplashBoard/Snapshots/<bundleID> - {DEFAULT GROUP}/`.
    static func slots(for app: LaunchImageApp) throws -> [LaunchImageSlot] {
        guard let dir = launchDirectory(for: app.bundleID) else { return [] }
        let fm = FileManager.default
        var out: [LaunchImageSlot] = []
        for name in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] {
            let ext = (name as NSString).pathExtension.lowercased()
            guard imageExtensions.contains(ext), !name.hasPrefix(".") else { continue }
            let full = dir + "/" + name
            var st = stat()
            guard lstat(full, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG, st.st_size > 0 else { continue }
            let (w, h) = (try? dimensions(ofFileAt: full)) ?? (0, 0)
            out.append(LaunchImageSlot(path: full, fileName: name, width: w, height: h, bytes: Int64(st.st_size)))
        }
        return out.sorted { $0.path < $1.path }
    }

    /// Locates `Library/SplashBoard/Snapshots/<bundleID> - {DEFAULT GROUP}/` by
    /// scanning the app data containers for the one whose metadata names this
    /// bundle ID. Grants access along the way.
    private static func launchDirectory(for bundleID: String) -> String? {
        try? Hotd0g.grant(appDataRoot)
        let fm = FileManager.default
        let relative = "Library/SplashBoard/Snapshots/\(bundleID) - {DEFAULT GROUP}"
        guard let uuids = try? fm.contentsOfDirectory(atPath: appDataRoot) else { return nil }
        for uuid in uuids {
            let container = appDataRoot + "/" + uuid
            try? Hotd0g.grant(container)
            guard containerIdentity(container) == bundleID else { continue }
            let dir = container + "/" + relative
            try? Hotd0g.grant(dir)
            var st = stat()
            if lstat(dir, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR { return dir }
            return nil   // right container, no launch images yet
        }
        return nil
    }

    /// Reads a launch image for preview. AAPL/KTX files are decoded by UIImage;
    /// PNG/JPEG decode directly.
    static func previewImage(for slot: LaunchImageSlot) -> UIImage? {
        guard let data = try? Hotd0g.readOptional(slot.path), let bytes = data else { return nil }
        return UIImage(data: bytes)
    }

    // MARK: - Apply / Restore

    /// Replaces `slot` with `photo`, re-encoded to the original's exact pixel
    /// size as PNG (iOS re-decodes it in place of the AAPL/KTX original). Keeps a
    /// one-time backup of the original under Samae's app support.
    static func apply(_ photo: UIImage, to slot: LaunchImageSlot, in app: LaunchImageApp) throws {
        guard slot.width > 0, slot.height > 0 else { throw LaunchImagesError.notFound }
        guard let photoData = photo.pngData() ?? photo.jpegData(compressionQuality: 1) else {
            throw LaunchImagesError.encodeFailed
        }
        let encoded = try render(photoData, width: slot.width, height: slot.height)
        guard encoded.count <= maxImageBytes else { throw LaunchImagesError.tooLarge }
        try backupIfNeeded(slot: slot, bundleID: app.bundleID)
        try Hotd0g.write(slot.path, encoded)
    }

    static func restore(_ slot: LaunchImageSlot, in app: LaunchImageApp) throws {
        let url = backupURL(for: slot, bundleID: app.bundleID)
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try Hotd0g.write(slot.path, try Data(contentsOf: url))
    }

    static func hasBackup(for slot: LaunchImageSlot, in app: LaunchImageApp) -> Bool {
        FileManager.default.fileExists(atPath: backupURL(for: slot, bundleID: app.bundleID).path)
    }

    static func clearBackup(for slot: LaunchImageSlot, in app: LaunchImageApp) {
        try? FileManager.default.removeItem(at: backupURL(for: slot, bundleID: app.bundleID))
    }

    // MARK: - Backups

    private static func backupURL(for slot: LaunchImageSlot, bundleID: String) -> URL {
        let folder = backupRoot.appendingPathComponent(bundleID, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appendingPathComponent(pathHash(slot.path) + "_" + slot.fileName)
    }

    private static func backupIfNeeded(slot: LaunchImageSlot, bundleID: String) throws {
        let url = backupURL(for: slot, bundleID: bundleID)
        if FileManager.default.fileExists(atPath: url.path) { return }
        guard let original = try Hotd0g.readOptional(slot.path) else { return }
        try original.write(to: url, options: .atomic)
    }

    private static func pathHash(_ s: String) -> String {
        var hash: UInt64 = 1469598103934665603
        for b in s.utf8 { hash = (hash ^ UInt64(b)) &* 1099511628211 }
        return String(hash, radix: 16)
    }

    // MARK: - Container metadata

    private static func containerIdentity(_ path: String) -> String? {
        let meta = path + "/.com.apple.mobile_container_manager.metadata.plist"
        if let data = ((try? Hotd0g.readOptional(meta)) ?? nil),
           let d = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
           let bid = d["MCMMetadataIdentifier"] as? String, bid.contains(".") {
            return bid
        }
        return nil
    }

    // MARK: - Image dimensions & rendering (ports GestaltX's AAPL/KTX handling)

    private static func dimensions(ofFileAt path: String) throws -> (Int, Int) {
        guard let raw = try Hotd0g.readOptional(path) else { throw LaunchImagesError.notFound }
        return try dimensions(Data(raw))   // normalize slice indices to 0-based
    }

    /// Pixel size of a launch image. AAPL (Apple's KTX-like launch container)
    /// stores width/height in its HEAD chunk; everything else goes through
    /// ImageIO.
    private static func dimensions(_ data: Data) throws -> (Int, Int) {
        let width: Int, height: Int
        if data.count >= 48, data.prefix(8) == Data([0x41, 0x41, 0x50, 0x4c, 0x0d, 0x0a, 0x1a, 0x0a]) {
            func word(_ offset: Int) -> Int {
                data[offset..<(offset + 4)].enumerated().reduce(0) { $0 | Int($1.element) << ($1.offset * 8) }
            }
            guard data[12..<16] == Data("HEAD".utf8), word(16) == 1 else { throw LaunchImagesError.encodeFailed }
            width = word(40); height = word(44)
        } else {
            guard let src = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                  let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int,
                  let h = props[kCGImagePropertyPixelHeight] as? Int else { throw LaunchImagesError.encodeFailed }
            width = w; height = h
        }
        guard width > 0, height > 0, width <= 4096, height <= 4096 else { throw LaunchImagesError.encodeFailed }
        return (width, height)
    }

    /// Aspect-fills `photo` into `width`×`height` on a black background and
    /// returns PNG bytes.
    private static func render(_ photo: Data, width: Int, height: Int) throws -> Data {
        guard width > 0, height > 0, width <= 4096, height <= 4096,
              let source = CGImageSourceCreateWithData(photo as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: max(width, height),
                  kCGImageSourceShouldCacheImmediately: true
              ] as CFDictionary),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            throw LaunchImagesError.encodeFailed
        }
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let scale = max(CGFloat(width) / CGFloat(image.width), CGFloat(height) / CGFloat(image.height))
        let w = CGFloat(image.width) * scale, h = CGFloat(image.height) * scale
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: (CGFloat(width) - w) / 2, y: (CGFloat(height) - h) / 2, width: w, height: h))
        guard let result = context.makeImage() else { throw LaunchImagesError.encodeFailed }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else {
            throw LaunchImagesError.encodeFailed
        }
        CGImageDestinationAddImage(dest, result, nil)
        guard CGImageDestinationFinalize(dest) else { throw LaunchImagesError.encodeFailed }
        return out as Data
    }
}
