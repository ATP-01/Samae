// SPDX-License-Identifier: GPL-3.0-only
//
//  MGQuery.m
//

#import "MGQuery.h"
#import <dlfcn.h>

typedef CFTypeRef _Nullable (*MGCopyAnswer_t)(CFStringRef);

id _Nullable MGQueryValue(NSString *name) {
    if (name.length == 0) return nil;
    static MGCopyAnswer_t fn = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void *h = dlopen("/usr/lib/libMobileGestalt.dylib", RTLD_LAZY);
        if (h) fn = (MGCopyAnswer_t)dlsym(h, "MGCopyAnswer");
    });
    if (fn == NULL) return nil;
    CFTypeRef result = fn((__bridge CFStringRef)name);
    if (result == NULL) return nil;
    return (__bridge_transfer id)result;
}
