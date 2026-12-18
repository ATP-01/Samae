// SPDX-License-Identifier: GPL-3.0-only
//
//  Hotd0g.swift
//  Swift wrapper over the AirBeep hotd0g shim (Hotd0gShim.{h,m}).
//
//  The shim reconnects after an interrupted/invalidated XPC connection and
//  writes files in place with open(O_WRONLY|O_TRUNC) instead of Foundation's
//  atomic temp-file + rename, which the granted sandbox extension does not
//  always cover. Samae's status-bar and call-tone tools go through it.
//

import Foundation
import Darwin

enum Hotd0gError: LocalizedError {
    case xpc(String)
    case access(String)
    case io(String)

    var errorDescription: String? {
        switch self {
        case .xpc(let s): return L("Could not reach the helper service: ") + s
        case .access(let s):
            let message = L("Could not obtain access: ") + s
            if !Hotd0g.hasCarrier {
                return message + "\n\n" + L("Set up a carrier folder under On My iPhone in Tools → Access.")
            }
            return message
        case .io(let s): return L("Read/write failed: ") + s
        }
    }
}

enum Hotd0g {
    // The Objective-C transport has one pending XPC reply/error slot. All
    // features share it, so a per-feature lock cannot prevent overlapping calls.
    // Recursive locking keeps grant + create/remove sequences together when
    // they call another wrapper method on the same worker thread.
    private static let transportLock = NSRecursiveLock()

    private static func withTransportLock<T>(_ operation: () throws -> T) rethrows -> T {
        transportLock.lock()
        defer { transportLock.unlock() }
        return try operation()
    }

    // MARK: - Dictionary helpers

    private static func dict(_ value: Any?) -> [String: Any] {
        if let d = value as? [String: Any] { return d }
        if let d = value as? NSDictionary {
            var out: [String: Any] = [:]
            for (k, v) in d { if let k = k as? String { out[k] = v } }
            return out
        }
        return [:]
    }

    private static func check(_ result: [String: Any]) throws {
        if result["ok"] as? Bool == true { return }
        let stage = result["stage"] as? String ?? "?"
        let detail = result["detail"] as? String ?? "unknown"
        switch stage {
        case "connect", "interrupted", "timeout": throw Hotd0gError.xpc(detail)
        case "open", "read", "write": throw Hotd0gError.io(detail)
        default: throw Hotd0gError.access(detail)
        }
    }

    // MARK: - Sandbox tokens (blobswap helper)

    /// Persisted sandbox-extension token strings copied from the blobswap
    /// hotd0g helper. Consuming one gives this process direct file access to
    /// the paths it covers, so the app runs under any Bundle ID without the
    /// exact profile App ID — and, where a token covers the path, file I/O
    /// skips the XPC grant dance entirely (the fast path below).
    private static let tokenDefaultsKey = "Samae.sandboxTokens.v1"
    private static let tokenLock = NSLock()
    /// Broad roots covered by imported blobswap tokens (persisted).
    private static var consumedRoots: Set<String> = []
    /// Narrow, in-process roots minted by the MCM class-7 escape (not persisted).
    private static var adoptedRoots: Set<String> = []

    /// Absolute roots currently covered by any consumed token.
    static var activeTokenPaths: [String] {
        tokenLock.lock(); defer { tokenLock.unlock() }
        return consumedRoots.union(adoptedRoots).sorted()
    }

    /// True when a broad imported blobswap token covers system paths, as
    /// opposed to the narrow MCM token that only covers its own target.
    static var hasBroadToken: Bool {
        tokenLock.lock(); defer { tokenLock.unlock() }
        return !consumedRoots.isEmpty
    }

    static var savedTokenStrings: [String] {
        UserDefaults.standard.stringArray(forKey: tokenDefaultsKey) ?? []
    }

    /// A blobswap token ends with the absolute path it covers, after `;`.
    private static func extractPath(from token: String) -> String? {
        guard let last = token.split(separator: ";").last else { return nil }
        let path = last.trimmingCharacters(in: .whitespacesAndNewlines)
        return path.hasPrefix("/") ? path : nil
    }

    private static func normalizePath(_ path: String) -> String {
        var p = path
        while p.count > 1 && p.hasSuffix("/") { p.removeLast() }
        if p.hasPrefix("/var/") { p = "/private" + p }
        return p
    }

    /// True when a consumed token (or an unsandboxed build) already covers the
    /// path, so a direct syscall works without any XPC grant.
    static func hasTokenCoverage(for path: String) -> Bool {
        if isUnsandboxed { return true }
        let target = normalizePath(path)
        // App Group container is always reachable from the app's own sandbox —
        // no XPC grant, no token needed.
        if let ag = appGroupRoot, target == ag || target.hasPrefix(ag + "/") {
            return true
        }
        tokenLock.lock(); let roots = consumedRoots.union(adoptedRoots); tokenLock.unlock()
        for root in roots where target == root || target.hasPrefix(root + "/") {
            return true
        }
        return false
    }

    /// Consumes any previously saved tokens on launch. Returns the live roots.
    @discardableResult
    static func consumeSavedTokens() -> [String] {
        let saved = savedTokenStrings
        guard !saved.isEmpty else { return [] }
        var okRoots: Set<String> = []
        for raw in saved where hd_consume_token(raw) >= 0 {
            if let p = extractPath(from: raw) { okRoots.insert(normalizePath(p)) }
        }
        tokenLock.lock()
        consumedRoots.formUnion(okRoots)
        let all = consumedRoots.sorted()
        tokenLock.unlock()
        return all
    }

    /// Parses newline-separated tokens, consumes them now, and persists the
    /// valid ones. Returns how many were consumed and the paths they added.
    @discardableResult
    static func importTokens(_ raw: String) -> (consumed: Int, paths: [String]) {
        let candidates = raw.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var validTokens = savedTokenStrings
        var consumedCount = 0
        var addedPaths: [String] = []
        for tok in candidates where hd_consume_token(tok) >= 0 {
            consumedCount += 1
            if let p = extractPath(from: tok) {
                let norm = normalizePath(p)
                tokenLock.lock(); consumedRoots.insert(norm); tokenLock.unlock()
                addedPaths.append(norm)
            }
            if !validTokens.contains(tok) { validTokens.append(tok) }
        }
        if consumedCount > 0 {
            UserDefaults.standard.set(validTokens, forKey: tokenDefaultsKey)
        }
        return (consumedCount, addedPaths)
    }

    static func clearImportedTokens() {
        UserDefaults.standard.removeObject(forKey: tokenDefaultsKey)
        tokenLock.lock(); consumedRoots.removeAll(); tokenLock.unlock()
    }

    /// Registers an in-process token (for example the MCM class-7 extension)
    /// so the direct-I/O fast path covers `path`. Not persisted: these tokens
    /// die with the process and are re-minted on the next launch.
    static func adoptTokenRoot(_ path: String) {
        let norm = normalizePath(path)
        tokenLock.lock()
        adoptedRoots.insert(norm)
        tokenLock.unlock()
    }

    // MARK: - Connection

    /// True when the binary carries the TrollStore no-sandbox entitlement, so
    /// every system path is reachable with a plain syscall and the XPC grant
    /// dance is unnecessary. Probed once against a directory no sandboxed app
    /// can open and no token ever covers, so token order can't fool it.
    static let isUnsandboxed: Bool = {
        let fd = open("/private/var/mobile/Media", O_RDONLY | O_DIRECTORY)
        if fd >= 0 { close(fd); return true }
        return false
    }()

    // MARK: - App Group container (always-reachable sandbox area)

    /// App Group IDs declared in our own code signature's
    /// `com.apple.security.application-groups` entitlement. Read lazily and
    /// dynamically (SecTask isn't in the public iOS SDK headers) so the app
    /// still builds on toolchains that don't link Security publicly.
    private static func entitledAppGroups() -> [String] {
        guard let sec = dlopen("/System/Library/Frameworks/Security.framework/Security", RTLD_NOW),
              let createP = dlsym(sec, "SecTaskCreateFromSelf"),
              let copyP = dlsym(sec, "SecTaskCopyValueForEntitlement") else { return [] }
        typealias CreateFn = @convention(c) (UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?
        typealias CopyFn = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?,
                                           UnsafeMutableRawPointer?) -> UnsafeMutableRawPointer?
        let create = unsafeBitCast(createP, to: CreateFn.self)
        let copy = unsafeBitCast(copyP, to: CopyFn.self)
        guard let taskRaw = create(nil) else { return [] }
        let task = Unmanaged<AnyObject>.fromOpaque(taskRaw)
        defer { task.release() }
        let key = "com.apple.security.application-groups" as CFString
        let keyPtr = Unmanaged.passUnretained(key).toOpaque()
        guard let valueRaw = copy(taskRaw, keyPtr, nil) else { return [] }
        let value = Unmanaged<AnyObject>.fromOpaque(valueRaw).takeRetainedValue()
        return value as? [String] ?? []
    }

    /// Absolute path of the first usable app-group container (nil when no
    /// group is entitled or none has a provisioned container). The container
    /// is a normal sandbox location — any file beneath it is readable and
    /// writable without any sandbox-extension token, so it's an always-safe
    /// staging area for stores like MCMExploit, MobileGestaltStore and the
    /// OTA/Screen Time helpers.
    static let appGroupRoot: String? = {
        let fm = FileManager.default
        for g in entitledAppGroups() where !g.isEmpty {
            if let url = fm.containerURL(forSecurityApplicationGroupIdentifier: g) {
                return normalizePath(url.path)
            }
        }
        return nil
    }()

    /// Identifier of the first usable app group, for diagnostics.
    static let appGroupIdentifier: String? = {
        let fm = FileManager.default
        for g in entitledAppGroups() where !g.isEmpty {
            if fm.containerURL(forSecurityApplicationGroupIdentifier: g) != nil { return g }
        }
        return nil
    }()

    /// True when a usable app-group container is reachable. Exposed for UI and
    /// for tools (OTA, MobileGestalt) that prefer the app group over carrier.
    static var hasAppGroup: Bool { appGroupRoot != nil }

    /// Build an absolute path under the app's own app-group container. Returns
    /// nil when no app group is entitled or provisioned, so callers can fall
    /// back to another route.
    static func appGroupPath(_ relative: String) -> String? {
        guard let root = appGroupRoot else { return nil }
        if relative.isEmpty { return root }
        let trimmed = relative.hasPrefix("/") ? String(relative.dropFirst()) : relative
        return root + "/" + trimmed
    }

    /// True when `path` lies inside an MCM container (app data container, app
    /// group, SystemGroup, ...). The class-7 part-path escape only mints a
    /// sandbox token for container targets; a raw system path such as
    /// `/private/var/mobile/Library` returns a query result but NO token.
    static func isMCMContainerPath(_ path: String) -> Bool {
        let p = normalizePath(path)
        let containers = [
            "/private/var/mobile/Containers/Data/Application",
            "/private/var/mobile/Containers/Data/InternalDaemon",
            "/private/var/mobile/Containers/Shared/AppGroup",
            "/private/var/mobile/Containers/Shared/SystemGroup",
            "/private/var/mobile/Containers/Bundle/Application",
            "/private/var/containers/Data/System",
            "/private/var/containers/Shared/AppGroup",
            "/private/var/containers/Shared/SystemGroup",
        ]
        for root in containers where p.hasPrefix(root + "/") { return true }
        return false
    }

    @discardableResult
    static func connect() -> Bool {
        if hasBroadToken { return true }
        return withTransportLock { dict(hd_connect())["ok"] as? Bool == true }
    }

    static func grant(_ path: String) throws {
        if isUnsandboxed { return }
        if hasTokenCoverage(for: path) { return }
        // Paths this process can already write (its own container, the app
        // group) need no escape; skipping MCM/XPC there avoids consuming a
        // one-shot token or failing on a mismatched signature.
        if access(path, W_OK) == 0 { return }
        // MCM-first, but only for MCM container paths. The class-7 token is
        // issued for the resolved part path only when that path belongs to an
        // MCM container; raw Library paths return no token (siriactionsd 4097 is
        // unavoidable there and needs a matching signing profile).
        // Only compiled into the main app — the widget extension doesn't
        // need the MCM machinery (it reads from the app group directly).
        #if !WIDGET_EXTENSION
        if tryMCMGrant(for: path), hasTokenCoverage(for: path) { return }
        #endif
        try withTransportLock { try check(dict(hd_grant_path(path))) }
    }

    #if !WIDGET_EXTENSION
    /// Attempt an MCM class-7 mint for `path` or its parent directory.
    /// Returns true when the mint succeeded (Hotd0g.adoptTokenRoot was then
    /// called by MCMExploit, so hasTokenCoverage will reflect it).
    @discardableResult
    private static func tryMCMGrant(for path: String) -> Bool {
        guard hasAppGroup else { return false }
        let normalized = normalizePath(path)
        // containermanagerd expects a directory. If the caller gave a file,
        // mint for its parent so sibling reads/writes are also covered.
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: normalized, isDirectory: &isDir)
        let parent = (normalized as NSString).deletingLastPathComponent
        let dirTarget: String
        if exists && isDir.boolValue {
            dirTarget = normalized
        } else if exists && !isDir.boolValue {
            dirTarget = parent
        } else if isMCMContainerPath(normalized) {
            // An inaccessible path inside an MCM container: the container
            // itself may still be tokenizable even though we cannot stat it.
            dirTarget = normalized
        } else {
            dirTarget = parent
        }
        guard !dirTarget.isEmpty, dirTarget != "/" else { return false }
        guard isMCMContainerPath(dirTarget) else { return false }
        return MCMExploit.acquireAutoToken(target: dirTarget)
    }
    #endif

    // MARK: - Carrier (blobswap route)

    /// UserDefaults key for the carrier folder's security-scoped bookmark.
    static let carrierDefaultsKey = "Samae.carrier.v1"

    /// Stores a carrier bookmark. The shim forges its FileProvider identifier
    /// for every grant, so this is the blobswap route's entry point.
    static func setCarrier(_ bookmark: Data) {
        hd_set_carrier(bookmark)
    }

    static var hasCarrier: Bool { hd_has_carrier() }

    /// Diagnostics for the carrier setup screen and the session log.
    static func carrierStatus() -> [String: Any] { dict(hd_carrier_status()) }

    /// A carrier is only useful when its bookmark carries a FileProvider
    /// identifier; a plain folder bookmark cannot be forged.
    static var carrierHasFpid: Bool {
        carrierStatus()["hasFpid"] as? Bool == true
    }

    /// Restores the saved carrier, if it is still valid. Returns its path.
    @discardableResult
    static func restoreCarrier() -> String? {
        guard let data = UserDefaults.standard.data(forKey: carrierDefaultsKey) else {
            return nil
        }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: [],
                                 relativeTo: nil, bookmarkDataIsStale: &stale),
              !stale else {
            UserDefaults.standard.removeObject(forKey: carrierDefaultsKey)
            return nil
        }
        _ = url.startAccessingSecurityScopedResource()
        hd_set_carrier(data)
        guard carrierHasFpid else {
            hd_set_carrier(nil)
            UserDefaults.standard.removeObject(forKey: carrierDefaultsKey)
            return nil
        }
        return url.path
    }

    /// Creates and persists a security-scoped bookmark for `url`, then hands it
    /// to the shim. Returns the folder path.
    @discardableResult
    static func saveCarrier(_ url: URL) throws -> String {
        guard url.startAccessingSecurityScopedResource() else {
            throw Hotd0gError.access(L("The folder could not be opened."))
        }
        let bookmark = try url.bookmarkData(options: [],
                                            includingResourceValuesForKeys: nil,
                                            relativeTo: nil)
        UserDefaults.standard.set(bookmark, forKey: carrierDefaultsKey)
        hd_set_carrier(bookmark)
        guard carrierHasFpid else {
            hd_set_carrier(nil)
            UserDefaults.standard.removeObject(forKey: carrierDefaultsKey)
            url.stopAccessingSecurityScopedResource()
            throw Hotd0gError.access(
                L("That folder is not a Files provider folder. Pick a folder under On My iPhone."))
        }
        return url.path
    }

    private static var carrierAutoTried = false

    /// Best-effort automatic carrier discovery so the user need not pick a
    /// folder by hand: a direct route (unsandboxed / token) needs none; else
    /// reuse the saved carrier, else probe iCloud / On-My-iPhone locations
    /// whose bookmark carries a FileProvider identifier and keep the first that
    /// works. Returns true when a usable route exists.
    @discardableResult
    static func autoDiscoverCarrier() -> Bool {
        if isUnsandboxed || hasBroadToken { return true }
        if carrierHasFpid { return true }
        if restoreCarrier() != nil, carrierHasFpid { return true }
        if carrierAutoTried { return carrierHasFpid }
        carrierAutoTried = true
        let fm = FileManager.default
        let docs = (NSHomeDirectory() as NSString).appendingPathComponent("Documents")
        // Primary self-carrier: a file in the app's own Documents. With
        // UIFileSharingEnabled + LSSupportsOpeningDocumentsInPlace the app is a
        // Files in-place provider, so this bookmark carries an fp: identifier —
        // no folder picking needed. The other paths are best-effort fallbacks.
        // iOS 27.3: the on-device LocalStorage FileProvider domain does not
        // reliably index a hidden dotfile, so its fp: identifier fails to resolve
        // and the forged hotd0g grant is "interrupted". A *visible* file is
        // indexed and its identifier resolves, matching a manually-picked folder.
        let carrierFile = (docs as NSString).appendingPathComponent("Samae.carrier")
        if !fm.fileExists(atPath: carrierFile) {
            try? Data("samae".utf8).write(to: URL(fileURLWithPath: carrierFile))
        }
        let legacyCarrier = (docs as NSString).appendingPathComponent(".samae-carrier")
        var candidates = [
            carrierFile, docs, legacyCarrier,
            "/private/var/mobile/Library/Mobile Documents",
            "/private/var/mobile/Library/Mobile Documents/com~apple~CloudDocs",
        ]
        if let u = fm.url(forUbiquityContainerIdentifier: nil)?.path { candidates.append(u) }
        for path in candidates {
            guard fm.fileExists(atPath: path),
                  let bm = try? URL(fileURLWithPath: path).bookmarkData(
                      options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            else { continue }
            hd_set_carrier(bm)
            if carrierHasFpid {
                UserDefaults.standard.set(bm, forKey: carrierDefaultsKey)
                SamaeLog.shared.append("[hotd0g] auto carrier: " + path)
                return true
            }
            hd_set_carrier(nil)
        }
        return false
    }

    // MARK: - File I/O

    /// Reads a whole file, or nil when it does not exist. When a consumed token
    /// covers the path, reads directly with a syscall instead of going over XPC.
    static func readOptional(_ path: String) throws -> Data? {
        if hasTokenCoverage(for: path) {
            let fd = open(path, O_RDONLY)
            if fd < 0 {
                if errno == ENOENT { return nil }
                throw Hotd0gError.io(String(cString: strerror(errno)) + " (open)")
            }
            defer { close(fd) }
            var out = Data()
            var buf = [UInt8](repeating: 0, count: 16384)
            while true {
                let n = Darwin.read(fd, &buf, buf.count)
                if n > 0 { out.append(contentsOf: buf[0..<n]) }
                else if n == 0 { break }
                else { throw Hotd0gError.io(String(cString: strerror(errno)) + " (read)") }
            }
            return out
        }
        return try withTransportLock {
            let result = dict(hd_read_file(path))
            if result["ok"] as? Bool == true { return result["data"] as? Data ?? Data() }
            if (result["errnoValue"] as? NSNumber)?.int32Value == ENOENT { return nil }
            try check(result)
            return nil
        }
    }

    /// Writes in place. The file must already exist (open without O_CREAT).
    /// When a consumed token covers the path, writes directly with a syscall.
    static func write(_ path: String, _ data: Data) throws {
        if hasTokenCoverage(for: path) {
            let fd = open(path, O_WRONLY | O_TRUNC)
            guard fd >= 0 else {
                throw Hotd0gError.io(String(cString: strerror(errno)) + " (open)")
            }
            defer { close(fd) }
            try writeAll(fd, data)
            return
        }
        try withTransportLock { try check(dict(hd_write_file(path, data))) }
    }

    /// Shared syscall write loop used by the token fast paths.
    private static func writeAll(_ fd: Int32, _ data: Data) throws {
        var ok = true
        data.withUnsafeBytes { raw in
            var remaining = raw.count
            var base = raw.baseAddress
            while remaining > 0 {
                let n = Darwin.write(fd, base, remaining)
                if n <= 0 { ok = false; break }
                remaining -= n
                base = base?.advanced(by: n)
            }
        }
        fsync(fd)
        if !ok { throw Hotd0gError.io(String(cString: strerror(errno)) + " (write)") }
    }

    /// Writes, creating the file if needed: grant the parent directory, then
    /// open with O_CREAT. The consumed sandbox extension is process-wide, so the
    /// Darwin open here sees the same access the shim's own writes do.
    static func writeCreating(_ path: String, _ data: Data) throws {
        try withTransportLock {
            let dir = (path as NSString).deletingLastPathComponent
            try grant(dir)
            try openWriteCreate(path, data, regrantDir: dir)
        }
    }

    private static func openWriteCreate(_ path: String, _ data: Data, regrantDir dir: String) throws {
        var fd = open(path, O_CREAT | O_WRONLY | O_TRUNC, 0o644)
        if fd < 0, errno == EACCES || errno == EPERM {
            try grant(dir)
            fd = open(path, O_CREAT | O_WRONLY | O_TRUNC, 0o644)
        }
        guard fd >= 0 else {
            throw Hotd0gError.io(String(cString: strerror(errno)) + " (open)")
        }
        defer { close(fd) }
        try writeAll(fd, data)
    }

    /// Removes a file after granting its parent directory.
    static func remove(_ path: String) throws {
        try withTransportLock {
            let dir = (path as NSString).deletingLastPathComponent
            try grant(dir)
            if unlink(path) != 0, errno != ENOENT {
                throw Hotd0gError.io(String(cString: strerror(errno)) + " (unlink)")
            }
        }
    }

    // MARK: - Immutable flag

    static func isLocked(_ path: String) -> Bool? {
        withTransportLock {
            let result = dict(hd_file_flags(path))
            guard result["ok"] as? Bool == true else { return nil }
            return (result["locked"] as? NSNumber)?.boolValue
        }
    }

    static func setLocked(_ path: String, _ locked: Bool) throws {
        try withTransportLock { try check(dict(hd_set_file_locked(path, locked))) }
    }

    // MARK: - Diagnostics / logging

    static func signingSummary() -> String {
        withTransportLock { dict(hd_signing_info())["summary"] as? String ?? "unknown" }
    }

    /// The signed application-identifier (e.g. `TEAM.bundle.id`).
    static var signingAppIdentifier: String {
        withTransportLock {
            dict(hd_signing_info())["applicationIdentifier"] as? String ?? ""
        }
    }

    /// True when the signature's application-identifier belongs to another app.
    /// siriactionsd refuses such clients with 4097 on the first message, which
    /// looks like a permission bug but is really a signing-profile mismatch.
    static func bundleMismatch() -> Bool {
        withTransportLock {
            (dict(hd_signing_info())["bundleMismatch"] as? NSNumber)?.boolValue ?? false
        }
    }

    private static var loggerInstalled = false
    static func installLogger() {
        withTransportLock {
            guard !loggerInstalled else { return }
            loggerInstalled = true
            hd_set_logger { _, message in
                // The callback can arrive on an XPC thread while another thread
                // holds transportLock. Keep logging independent of that lock;
                // append enqueues its UI update without waiting for the main actor.
                guard let message else { return }
                SamaeLog.shared.append("[hotd0g] " + String(cString: message))
            }
        }
    }
}
