// SPDX-License-Identifier: GPL-3.0-only
//
//  AccessBridge.swift
//  Objective-C-callable grant over Samae's own Hotd0g stack, so the csstore
//  reader (CSStore) reaches files through the single access path — token fast
//  path, auto carrier, siriactionsd grant — with no second sandbox escape.
//

import Foundation

@objc(SamaeAccess)
final class SamaeAccess: NSObject {
    @objc static func grant(_ path: String) -> Bool {
        Hotd0g.autoDiscoverCarrier()
        do { try Hotd0g.grant(path); return true } catch { return false }
    }
}
