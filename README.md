<p align="center">
  <img src="Sources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="Samae" width="112" height="112">
</p>

<h1 align="center">Samae</h1>

<p align="center">
  <a href="https://github.com/Mikasa-san/Samae/releases/latest"><img src="https://img.shields.io/badge/version-0.1.9-blue" alt="Version"></a>
  <a href="#download"><img src="https://img.shields.io/badge/iOS-26.0%2B-black?logo=apple" alt="Platform"></a>
  <a href="https://github.com/Mikasa-san/Samae"><img src="https://img.shields.io/badge/Swift-SwiftUI-orange?logo=swift" alt="SwiftUI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-blue" alt="License"></a>
</p>

An iOS customization utility for Wallet card artwork, custom app icons, app badges, status bar overrides, camera switches, system tweaks, call recording tones, Shortcuts, and Control Center widgets. Supports **iOS 26.0 and above**.

## Features

| Category | Tools |
| --- | --- |
| Wallet Card Face | Browse Wallet passes, card detail page, interactive drag & pinch-to-zoom crop (`1536×969`), automatic backup, backup history & one-tap restore |
| Passcode Theme | Import ZIP / `.passthm` digit artwork, preview all ten keys, inspect system caches automatically, apply with verified backups, restore saved artwork, and optionally refresh SpringBoard |
| Custom App Icons | Replace Home Screen app icons with square drag/zoom crop, auto-hide original apps in place, single or full layout restore |
| App Badges | Customize any app's Home Screen red badge (number or text), or clear all badges at once |
| Status Bar | Carrier name (dual-SIM), network type (`5G` / `5GA` / `5G+` / `4G` / `LTE` / Satellite, iOS 27+), cellular bars, clock text, battery percentage, Wi-Fi bars, hide system icons (VPN, Location, Rotation Lock, Alarm, Silent Bell, Focus, Bluetooth on iOS 27+), one-tap restore |
| Camera | Verified native Camera switches (Live histogram, Telephoto zoom PIP, Viewfinder pro indicators / shutter speed / white balance, Dual front & rear video) |
| System Tweaks | Show seconds in system time (`HH:mm:ss`, Date & Time — does not affect status bar), status bar build version, freeze Clock icon second hand, Metal performance HUD, accessory developer mode |
| Call Recording Tones | Silence call recording start/stop disclosure tones, automatic backup & restore |
| Shortcuts & Control Center | App Intents (Clear Badges & Respring, Clear All App Badges, Clear App Badge for a single app, Refresh SpringBoard) & iOS 18+ Control Center widgets |
| Refresh SpringBoard | Built-in NeoSpring respring |
| Diagnostics & Languages | Built-in log viewer; English, Simplified Chinese and Traditional Chinese. Passcode Theme uses English. |

### Passcode Theme

Open **Tools → Passcode Theme**. This tool uses the same native Form sections and action rows as the other Facet tools. Its labels, import status, result messages and diagnostics are in English.

**Import Theme** accepts ZIP or ZIP-based `.passthm` archives containing a complete 0–9 image set, including TelephonyUI filenames such as `en-2-A B C--white.png`. The tool displays the actual ten key images in a compact grid. Import progress and any error remain visible after Files closes. Saved themes contain the digit images only; complete older digit themes remain loadable.

1. Open the tool and import a theme. Facet automatically examines existing PNG caches in `TelephonyUI-8`, `TelephonyUI-9` and `TelephonyUI-10` under `/private/var/mobile/Library/Caches`. Import stays available while preparation runs. A failed check displays the reason and a retry action; no manual check is required in the normal flow. Apply becomes available once the imported theme and system keypad are both ready.
2. Select **Apply** in the top-right toolbar, matching the other Facet tools. Facet prepares artwork at the existing images' native sizes, saves persistent copies of the originals, writes replacements, and reads the files back to verify them. A failed operation attempts to restore the prior bytes and reports any recovery failure. Apply uses the native toolbar style in both light and dark appearances.
3. After a successful Apply or Restore, the result alert offers **Refresh SpringBoard** and **Later**, as in the other Facet tools. Check your Lock Screen first. If the previous artwork is still visible, choose **Refresh SpringBoard**; otherwise choose **Later**. Refresh runs only after that explicit tap. A failed operation shows an error without offering a refresh.
4. Use **Restore original passcode theme** in the final section at the bottom to restore and verify the saved artwork. The first backup contains the images on the phone before Facet changed them, including artwork installed by another app; it is not necessarily Apple's factory artwork.

Keypad writes use the Library access already obtained for inspection, without a mandatory second grant for each TelephonyUI directory. The existing-file writer validates the opened descriptor before truncation, handles interrupted and partial writes, checks synchronization, and retains transaction readback and recovery. Device errors identify the failing operation. Cache discovery and unsupported image layouts can also prevent Apply from becoming available.

**Device report:** a user reported successful Apply on an **iPhone 16 Pro running iOS 27.3 (build 24C65)**, with the new artwork visible without refreshing SpringBoard. This is one user's device report, not validation of Restore, the optional refresh action, or other devices and OS versions. File readback verifies the stored bytes; the Lock Screen appearance must still be checked on the device.

#### Verification

On macOS 13 or later with a Swift 5.9+ toolchain, `scripts/test-lock-screen.sh` checks the archive parser, staged import lifecycle, saved themes and migration of complete older digit themes. The first run fetches the pinned ZIPFoundation dependency.

`scripts/test-keypad-artwork.sh` tests the production path helper and existing-file writer on isolated real macOS files: replacement with shorter data, missing-file preservation, `/var` aliases, and rejection of symbolic links, directories and disallowed paths. Additional tests cover interrupted/partial writes and recovery failures. These checks do not exercise iOS access grants.

With Xcode, an iOS Simulator runtime and XcodeGen installed, `scripts/test-keypad-ui.sh` exercises the production screen and importer in an isolated simulator host. It selects synthetic `.passthm` and ZIP files through Apple's Files picker, checks cancellation/reopening and preservation after an invalid import, and verifies English feature text with English and Vietnamese launch languages. Automatic preparation uses in-memory keypad fixtures. Opt-in fixture writes exercise success/error feedback and the optional refresh callback; successful alerts in these tests refer only to synthetic files. Light/dark screenshots include the enabled top-right Apply button and the final Restore action. The harness does not write device caches or perform a real SpringBoard refresh. Full-app startup, physical-device cache changes, iCloud and third-party file providers remain outside this UI test's scope. Logs, source hashes and screenshots are retained in `KEYPAD_UI_RESULT_DIR` (CI defaults to `$RUNNER_TEMP/facet-keypad-ui-results`).

## Compatibility

- **iOS 26.0 and above** (requires a `blobswap`/`hotd0g`-compatible build).
- **Status Bar**: automatically uses the classic `statusBarOverrides` struct on **iOS 16–26** and `StatusBarOverrides.archive` on **iOS 27+**.
- **Control Center Widgets**: requires **iOS 18.0+**.

## Screenshots

<p align="center">
  <img src="docs/facet-tools.png" alt="Tools" width="22%">
  <img src="docs/app-card-list.png" alt="Wallet Cards" width="22%">
  <img src="docs/statusbar-page.png" alt="Status Bar" width="22%">
  <img src="docs/facet-about.png" alt="About" width="22%">
</p>

## Download

Download the IPA from [Releases](https://github.com/Mikasa-san/Samae/releases/latest). No App Group or pairing file required.

On first launch, open **Tools → Access → Set Up Access** and pick any folder under *On My iPhone*. That folder is only used as a FileProvider carrier bookmark for the sandbox escape; its contents are never read.

When self-signing, make sure the app's Bundle ID matches your provisioning profile's App ID (or use a wildcard profile), or install via SideStore, AltStore, or LiveContainer.

## Credits

- [huami1314 — Facet (base project)](https://github.com/huami1314/Facet)
- [lostfnm / Simon Münch — hotd0g](https://github.com/lostfnm/hotd0g)
- [rooootdev — blobswap](https://github.com/rooootdev/blobswap)
- [rooootdev — NeoSpring](https://github.com/rooootdev/neospring)
- [LinkPass888 — AirBeep](https://github.com/LinkPass888/AirBeep)
- [leminlimez — Nugget](https://github.com/leminlimez/Nugget)
