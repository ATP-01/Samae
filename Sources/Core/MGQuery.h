// SPDX-License-Identifier: GPL-3.0-only
//
//  MGQuery.h
//  Reads the LIVE MobileGestalt value for a plaintext key name via
//  MGCopyAnswer, so toggles reflect the device's real capability state
//  (hardware defaults and applied overrides) instead of only this app's
//  CacheExtra writes — which iOS can merge/clear on reboot.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Current MobileGestalt answer for `name` (e.g. "DeviceSupportsDynamicIsland"),
/// or nil when the key is unreadable in this process.
id _Nullable MGQueryValue(NSString *name);

NS_ASSUME_NONNULL_END
