// SPDX-License-Identifier: GPL-3.0-only
// Edit only icon slots, including folder pages. Never rewrite unrelated plist metadata.
import Foundation

enum IconLayout {
    typealias Layout = [String: Any]

    static func validBundleID(_ value: String) -> Bool {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count > 1 && parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy {
                $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-")
            }
        }
    }

    /// Only record positions where the original was actually displaced. An app
    /// launched from the App Library alone has no Home Screen slot to restore.
    static func update(
        _ layout: inout Layout, bundle: String, clip: String,
        wasReplaced: Bool, hideOriginal: Bool?
    ) -> Bool {
        let hasOriginal = contains(bundle, in: layout)
        var restored = false
        var keptClip = false
        let keepPosition = hideOriginal == true && !hasOriginal
        edit(&layout) { id in
            guard id == clip else {
                return id
            }
            if keepPosition && !keptClip {
                keptClip = true
                return clip
            }
            if wasReplaced && !hasOriginal && !restored && !keepPosition {
                restored = true
                return bundle
            }
            return nil
        }

        guard let hideOriginal else {
            return false
        }
        if hideOriginal && hasOriginal {
            edit(&layout) { $0 == bundle ? clip : $0 }
            return true
        }
        if !keptClip {
            var pages = layout["iconLists"] as? [Any] ?? []
            if var last = pages.last as? [Any] {
                last.append(clip)
                pages[pages.count - 1] = last
            } else {
                pages.append([clip])
            }
            layout["iconLists"] = pages
        }
        return hideOriginal && keptClip && wasReplaced
    }

    static func contains(_ id: String, in layout: Layout) -> Bool {
        var copy = layout
        var found = false
        edit(&copy) { value in
            if value == id {
                found = true
            }
            return value
        }
        return found
    }

    private static func edit(_ layout: inout Layout, transform: (String) -> String?) {
        for key in ["buttonBar", "iconLists"] {
            if let slots = layout[key] as? [Any] {
                layout[key] = editSlots(slots, transform: transform)
            }
        }
    }

    private static func editSlots(_ slots: [Any], transform: (String) -> String?) -> [Any] {
        slots.compactMap { slot -> Any? in
            if let id = slot as? String {
                return transform(id)
            }
            if let page = slot as? [Any] {
                return editSlots(page, transform: transform)
            }
            if var folder = slot as? Layout, let pages = folder["iconLists"] as? [Any] {
                folder["iconLists"] = editSlots(pages, transform: transform)
                return folder
            }
            return slot
        }
    }
}
