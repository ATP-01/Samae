// SPDX-License-Identifier: GPL-3.0-only
//  CSSandbox.h — access shim: routes the csstore reader's grant calls through
//  Samae's own Hotd0g stack (see AccessBridge.swift / SamaeAccess).
#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
int64_t CSGrantAccess(NSString *path, NSString *_Nullable *_Nullable method);
void CSReleaseGrant(int64_t handle);
NSArray<NSString *> *CSArguments(void);
NSArray<NSString *> *CSEntitledAppGroups(void);
NSString *_Nullable CSResolvedAppGroup(void);
NS_ASSUME_NONNULL_END
