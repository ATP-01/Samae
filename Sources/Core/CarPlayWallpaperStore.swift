// SPDX-License-Identifier: GPL-3.0-only
//
//  CarPlayWallpaperStore.swift
//  Overwrites the CarPlay wallpaper image cache (.cpbitmap files) with your own
//  photos, rendered into each file's original geometry. Access goes through
//  hotd0g; the container is found via LaunchServices (AppCatalog) or a scan.
//  Inspired by CarCanvas (leminlimez/CarCanvas).
//

import Foundation
import Darwin
import CoreGraphics
import ImageIO
import UIKit

struct CarPlayWallpaperItem: Identifiable, Hashable {
    enum Appearance: String { case dark, light, unknown }
    let path: String
    let fileName: String
    let appearance: Appearance
    let bytes: Int
    var id: String { path }
}

enum CarPlayWallpaperStore {
    static let bundleID = "com.apple.CarPlayWallpaper"
    static let cacheRelative = "Library/Caches/MappedImageCache/com.apple.CarPlayApp.wallpaper-images"
    private static let appContainers = "/private/var/mobile/Containers/Data/Application"
    private static let filePattern = #"^CARWallpaper[A-Za-z]+-(Dark|Light)(-\d+)?\.cpbitmap$"#
    private static let fm = FileManager.default

    // MARK: - Discovery

    /// Returns the CarPlay wallpaper cache directory, granting access first.
    static func locateCacheDir(log: (String) -> Void = { _ in }) throws -> String {
        try? Hotd0g.grant(appContainers)
        // 1) LaunchServices: the container UUID registered for CarPlayWallpaper.
        if let uuid = AppCatalog.entries().first(where: { $0.bundleID == bundleID })?.containerUUID {
            let dir = appContainers + "/" + uuid + "/" + cacheRelative
            try? Hotd0g.grant(appContainers + "/" + uuid)
            if dirExists(dir) { log("found CarPlay cache via LaunchServices"); return dir }
        }
        // 2) Scan every Application container for the fixed cache path.
        if let uuids = try? fm.contentsOfDirectory(atPath: appContainers) {
            for uuid in uuids {
                let container = appContainers + "/" + uuid
                try? Hotd0g.grant(container)
                let dir = container + "/" + cacheRelative
                if dirExists(dir) { log("found CarPlay cache by scan: \(uuid)"); return dir }
            }
        }
        throw CarPlayError.cacheNotFound
    }

    private static func dirExists(_ path: String) -> Bool {
        var st = stat()
        return lstat(path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFDIR
    }

    /// The CarPlay wallpaper cache files (CARWallpaper*-Dark/Light.cpbitmap).
    static func list(log: (String) -> Void = { _ in }) throws -> [CarPlayWallpaperItem] {
        let dir = try locateCacheDir(log: log)
        guard let regex = try? NSRegularExpression(pattern: filePattern) else { return [] }
        let names = (try? fm.contentsOfDirectory(atPath: dir)) ?? []
        var items: [CarPlayWallpaperItem] = []
        for name in names.sorted() {
            let range = NSRange(name.startIndex..., in: name)
            guard regex.firstMatch(in: name, range: range) != nil else { continue }
            let path = dir + "/" + name
            var st = stat()
            guard lstat(path, &st) == 0, (st.st_mode & S_IFMT) == S_IFREG else { continue }
            let appearance: CarPlayWallpaperItem.Appearance =
                name.contains("-Dark") ? .dark : (name.contains("-Light") ? .light : .unknown)
            items.append(CarPlayWallpaperItem(path: path, fileName: name,
                                              appearance: appearance, bytes: Int(st.st_size)))
        }
        log("CarPlay cache files: \(items.count)")
        return items
    }

    // MARK: - Backups (app Documents)

    private static var backupDir: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Samae/CarPlayWallpaperBackups", isDirectory: true)
    }
    private static func backupURL(_ fileName: String) -> URL { backupDir.appendingPathComponent(fileName) }
    static func hasBackup(_ fileName: String) -> Bool { fm.fileExists(atPath: backupURL(fileName).path) }
    static var hasAnyBackup: Bool {
        (try? fm.contentsOfDirectory(atPath: backupDir.path))?.isEmpty == false
    }

    private static func backUpOnce(path: String, fileName: String) throws {
        guard !hasBackup(fileName) else { return }
        try? fm.createDirectory(at: backupDir, withIntermediateDirectories: true)
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)) else { throw CarPlayError.backupFailed }
        try data.write(to: backupURL(fileName), options: .atomic)
    }

    // MARK: - Apply

    /// Renders `imageData` into the geometry of `item`'s original .cpbitmap and
    /// overwrites it in place, backing up the original first.
    static func apply(imageData: Data, to item: CarPlayWallpaperItem,
                      order: CPBitmapTemplate.ChannelOrder,
                      log: (String) -> Void = { _ in }) throws {
        let dir = try locateCacheDir(log: log)
        let path = dir + "/" + item.fileName
        let url = URL(fileURLWithPath: path)
        guard let original = try? Data(contentsOf: url) else { throw CarPlayError.cacheNotFound }

        // Target geometry from the original file.
        guard let pixelSize = CPBitmapTemplate.pixelSize(original) ?? pixelSizeViaSystem(url) else {
            throw CarPlayError.renderFailed
        }
        guard let image = decodedImage(imageData, fitting: pixelSize) else { throw CarPlayError.renderFailed }

        // Render to a .cpbitmap payload: prefer the system writer, else the template.
        let payload = try encode(image, original: original, pixelSize: pixelSize, order: order, log: log)

        try backUpOnce(path: path, fileName: item.fileName)
        try? Hotd0g.grant(dir)
        do { try payload.write(to: url) }
        catch { throw CarPlayError.io(error.localizedDescription) }
        guard let check = try? Data(contentsOf: url), check == payload else { throw CarPlayError.verifyFailed }
        log("overwrote \(item.fileName) (\(payload.count) bytes)")
    }

    private static func encode(_ image: CGImage, original: Data, pixelSize: CGSize,
                               order: CPBitmapTemplate.ChannelOrder, log: (String) -> Void) throws -> Data {
        if CCBitmapWriterIsAvailable() {
            let tmp = fm.temporaryDirectory.appendingPathComponent("cp-\(UUID().uuidString).cpbitmap")
            defer { try? fm.removeItem(at: tmp) }
            var err: NSError?
            if CCWriteCPBitmap(image, tmp, &err), let data = try? Data(contentsOf: tmp),
               CPBitmapTemplate.hasCPBitmapSignature(data),
               CPBitmapTemplate.pixelSize(data) == pixelSize {
                return data
            }
            log("system CPBitmap writer unavailable/mismatch; using template")
        }
        let template = try CPBitmapTemplate.parse(original)
        guard pixelSize == CGSize(width: CGFloat(template.width), height: CGFloat(template.height)) else {
            throw CarPlayError.renderFailed
        }
        return try template.render(image: image, order: order)
    }

    // MARK: - Restore

    static func restore(_ item: CarPlayWallpaperItem, log: (String) -> Void = { _ in }) throws {
        let dir = try locateCacheDir(log: log)
        let url = URL(fileURLWithPath: dir + "/" + item.fileName)
        guard let data = try? Data(contentsOf: backupURL(item.fileName)) else { throw CarPlayError.backupFailed }
        try? Hotd0g.grant(dir)
        do { try data.write(to: url) }
        catch { throw CarPlayError.io(error.localizedDescription) }
        try? fm.removeItem(at: backupURL(item.fileName))
        log("restored \(item.fileName)")
    }

    // MARK: - Image helpers

    private static func pixelSizeViaSystem(_ url: URL) -> CGSize? {
        var err: NSError?
        guard let image = CCCopyCPBitmapImage(url, &err) else { return nil }
        return CGSize(width: CGFloat(image.width), height: CGFloat(image.height))
    }

    /// Decodes a photo and center-crops (aspect fill) to the target size.
    private static func decodedImage(_ data: Data, fitting size: CGSize) -> CGImage? {
        guard size.width >= 1, size.height >= 1, size.width <= 16_384, size.height <= 16_384,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let photo = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: min(max(Int(size.width), Int(size.height)) * 2, 16_384)
              ] as CFDictionary) else { return nil }
        let w = Int(size.width), h = Int(size.height)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        let rect = CPBitmapTemplate.aspectFillRect(
            imageSize: CGSize(width: CGFloat(photo.width), height: CGFloat(photo.height)),
            targetSize: size, center: CGPoint(x: 0.5, y: 0.5))
        ctx.draw(photo, in: rect)
        return ctx.makeImage()
    }

    /// Small preview of a cache file for the UI.
    static func preview(of item: CarPlayWallpaperItem) -> UIImage? {
        guard (try? Hotd0g.grant((item.path as NSString).deletingLastPathComponent)) != nil else { return nil }
        let url = URL(fileURLWithPath: item.path)
        var err: NSError?
        if let cg = CCCopyCPBitmapImage(url, &err) { return UIImage(cgImage: cg) }
        if let data = try? Data(contentsOf: url), let t = try? CPBitmapTemplate.parse(data),
           let cg = t.preview() { return UIImage(cgImage: cg) }
        return nil
    }
}
