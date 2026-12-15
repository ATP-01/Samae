//
//  Hotd0gShim.h
//  AirBeep
//
//  Based on hotd0g by Simon Münch (lostfnm):
//  https://github.com/lostfnm/hotd0g
//

/*
     hotd0g - A sandbox escape for iOS 15.0 - 27.3 (RC).
     Copyright (C) 2026 Simon Münch (lostfnm)

     This program is free software: you can redistribute it and/or modify
     it under the terms of the GNU General Public License as published by
     the Free Software Foundation, either version 3 of the License, or
     (at your option) any later version.

     This program is distributed in the hope that it will be useful,
     but WITHOUT ANY WARRANTY; without even the implied warranty of
     MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
     GNU General Public License for more details.

     You should have received a copy of the GNU General Public License
     along with this program.  If not, see <https://www.gnu.org/licenses/>.
*/

#ifndef Hotd0gShim_h
#define Hotd0gShim_h

#import <Foundation/Foundation.h>

/// The shim blocks on XPC replies, so it must be callable from the background
/// queue the Swift transport uses, never from the main actor.
#define HD_SWIFT_NONISOLATED __attribute__((swift_attr("nonisolated")))

NS_ASSUME_NONNULL_BEGIN

typedef void (*HDLogCallback)(void * _Nullable context, const char * _Nullable message);

/// Receives the shim's diagnostic lines. Called from whichever thread is doing
/// the work; the callback may be invoked concurrently with itself.
HD_SWIFT_NONISOLATED
void hd_set_logger(HDLogCallback _Nullable log);

/// Connects to `com.apple.siri.VoiceShortcuts.xpc`. Safe to call repeatedly;
/// reuses the live connection when one is still valid.
///
/// Returns @{ @"ok": @YES/@NO, @"stage": NSString, @"detail": NSString }.
HD_SWIFT_NONISOLATED
NSDictionary<NSString *, id> *hd_connect(void);

/// Provides the carrier bookmark used by the blobswap route. The bookmark must
/// come from a folder the user picked under "On My iPhone" (a FileProvider
/// LocalStorage URL); its FileProvider identifier is rewritten for each grant.
/// Pass nil to clear it. Set it before the first grant.
HD_SWIFT_NONISOLATED
void hd_set_carrier(NSData * _Nullable bookmark);

/// Whether a carrier bookmark is currently set.
HD_SWIFT_NONISOLATED
BOOL hd_has_carrier(void);

/// Carrier diagnostics: `set`, `length`, and (when set) `hasFpid` / `fpid`.
HD_SWIFT_NONISOLATED
NSDictionary<NSString *, id> *hd_carrier_status(void);

/// Grants the process sandbox access to `path` and everything beneath it.
/// Uses blobswap's carrier/FileProvider route when a carrier is set and the
/// path is under Media, Containers, or Library; otherwise falls back to the
/// hotd0g LocalStorage `fid=<inode>` / plain-bookmark routes.
///
/// Returns @{ @"ok": @YES/@NO, @"stage": NSString, @"detail": NSString,
///            @"path": NSString (on success) }.
HD_SWIFT_NONISOLATED
NSDictionary<NSString *, id> *hd_grant_path(NSString *path);

/// Reads a whole file. Grants access to the parent directory first.
///
/// Returns @{ @"ok": @YES/@NO, @"stage": NSString, @"detail": NSString,
///            @"data": NSData (on success), @"errnoValue": NSNumber }.
HD_SWIFT_NONISOLATED
NSDictionary<NSString *, id> *hd_read_file(NSString *path);

/// Writes a whole file in place. Grants access to the parent directory first.
/// The caller is responsible for reading the file back to verify the write.
///
/// Returns @{ @"ok": @YES/@NO, @"stage": NSString, @"detail": NSString,
///            @"errnoValue": NSNumber }.
HD_SWIFT_NONISOLATED
NSDictionary<NSString *, id> *hd_write_file(NSString *path, NSData *data);

/// Reads the file flags of `path` (grants access to the parent directory first).
///
/// Returns @{ @"ok": @YES/@NO, @"stage": NSString, @"detail": NSString,
///            @"flags": NSNumber, @"locked": NSNumber (on success) }.
HD_SWIFT_NONISOLATED
NSDictionary<NSString *, id> *hd_file_flags(NSString *path);

/// Sets or clears only the user-immutable flag (UF_IMMUTABLE) of `path` and
/// reads the flags back to confirm. A locked file rejects writes, deletion, and
/// renaming until it is unlocked again.
///
/// Returns @{ @"ok": @YES/@NO, @"stage": NSString, @"detail": NSString,
///            @"locked": NSNumber, @"errnoValue": NSNumber (on failure) }.
HD_SWIFT_NONISOLATED
NSDictionary<NSString *, id> *hd_set_file_locked(NSString *path, BOOL locked);

/// Reports the running signature: whether `com.apple.developer.siri` is present,
/// the team identifier, the application identifier, and whether the embedded
/// profile mentions the entitlement. Diagnostic only; never throws.
///
/// Returns @{ @"siriEntitlement": NSString (present/absent/unknown),
///            @"teamIdentifier": NSString, @"applicationIdentifier": NSString,
///            @"profilePresent": NSNumber, @"profileHasSiri": NSNumber,
///            @"summary": NSString }.
HD_SWIFT_NONISOLATED
NSDictionary<NSString *, id> *hd_signing_info(void);

/// Consumes a sandbox-extension token string (e.g. copied from the blobswap
/// hotd0g helper) and returns the extension handle, or a negative value on
/// failure. A consumed token grants this process direct file access to the
/// paths it covers, so Facet can run under any Bundle ID without the exact
/// profile App ID.
HD_SWIFT_NONISOLATED
int64_t hd_consume_token(NSString *token);

NS_ASSUME_NONNULL_END

#endif /* Hotd0gShim_h */
