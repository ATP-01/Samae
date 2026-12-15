import Foundation

/// One-time migration of the app's on-disk storage folder from the old
/// "Facet" name (used by the project this app was forked from) to "Samae".
///
/// Every store keeps its data under `<Documents>/Samae/…` now; older builds
/// used `<Documents>/Facet/…`. This moves the whole folder across on first
/// launch so existing backups, imports and theme state carry over instead of
/// being left behind under the old name.
enum StorageMigration {
    private static let doneKey = "Samae.migration.facetToSamae"

    static func run() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }

        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let old = docs.appendingPathComponent("Facet", isDirectory: true)
        let new = docs.appendingPathComponent("Samae", isDirectory: true)

        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: old.path, isDirectory: &isDir), isDir.boolValue else {
            defaults.set(true, forKey: doneKey)
            return
        }

        if !fm.fileExists(atPath: new.path) {
            // Nothing at the new location yet: a straight rename.
            do { try fm.moveItem(at: old, to: new) }
            catch { merge(old: old, into: new, fm: fm) }
        } else {
            // New folder already exists: merge old contents into it.
            merge(old: old, into: new, fm: fm)
        }

        defaults.set(true, forKey: doneKey)
    }

    /// Moves every item from `old` into `new`, keeping existing files in `new`
    /// (newer data wins). Removes `old` afterwards when it ends up empty.
    private static func merge(old: URL, into new: URL, fm: FileManager) {
        try? fm.createDirectory(at: new, withIntermediateDirectories: true)
        let items = (try? fm.contentsOfDirectory(at: old,
                                                 includingPropertiesForKeys: nil)) ?? []
        for item in items {
            let dest = new.appendingPathComponent(item.lastPathComponent)
            if fm.fileExists(atPath: dest.path) { continue }
            try? fm.moveItem(at: item, to: dest)
        }
        if let remaining = try? fm.contentsOfDirectory(at: old,
                                                       includingPropertiesForKeys: nil),
           remaining.isEmpty {
            try? fm.removeItem(at: old)
        }
    }
}
