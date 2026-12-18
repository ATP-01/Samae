<p align="center">
  <img src="docs/icon-rounded.png" alt="Samae" width="112" height="112">
</p>

<h1 align="center">Samae</h1>

<p align="center">
  <a href="https://github.com/Mikasa-san/Samae/releases/latest"><img src="https://img.shields.io/badge/version-1.8-blue" alt="Version"></a>
  <a href="#install"><img src="https://img.shields.io/badge/iOS-26.0%2B-black?logo=apple" alt="Platform"></a>
  <a href="https://github.com/Mikasa-san/Samae"><img src="https://img.shields.io/badge/Swift-SwiftUI-orange?logo=swift" alt="SwiftUI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPLv3-blue" alt="License"></a>
</p>

<p align="center">
  <a href="https://www.paypal.me/hitoris">
    <img src="https://img.shields.io/badge/%F0%9F%92%96%20Donate-Keep%20this%20project%20up-ff5fa2?style=for-the-badge&logo=paypal&logoColor=white&labelColor=ff8fc7" alt="Donate via PayPal" height="46">
  </a>
</p>

<p align="center"><b>💖 Love Samae? A little donation helps keep this project up! 💖</b></p>

An iOS customization toolbox: custom app icons and themes, animated wallpapers, the Lock Screen passcode theme, Home Screen presets, badges, the status bar, hidden system tweaks, and the device restriction switches — all with automatic backups. **No jailbreak** — just pick a folder once to grant access. Requires **iOS 26.0 or later**.

## Screenshots

<table align="center">
  <tr>
    <td align="center"><img src="docs/screenshots/01-tools.png" alt="Tools" width="220"><br><b>Tools</b></td>
    <td align="center"><img src="docs/screenshots/02-system-tweaks.png" alt="System Tweaks" width="220"><br><b>System Tweaks</b></td>
    <td align="center"><img src="docs/screenshots/03-right-to-left.png" alt="Force right-to-left layout" width="220"><br><b>Right-to-left layout</b></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/04-status-bar.png" alt="Status Bar" width="220"><br><b>Status Bar</b></td>
    <td align="center"><img src="docs/screenshots/05-call-recording-tones.png" alt="Call Recording Tones" width="220"><br><b>Call Recording Tones</b></td>
    <td align="center"><img src="docs/screenshots/06-about.png" alt="About" width="220"><br><b>About</b></td>
  </tr>
</table>

## Features

| Tool | What it does |
| --- | --- |
| **Custom App Icons** | Set your own icon for any app, or apply full icon themes from a modern grid/list browser — online theme repos (paste your own JSON), your saved themes, or a theme folder named by bundle ID. Only themes apps you actually have installed, and you can leave Clock and Calendar untouched so their live icons keep animating. |
| **Home Screen Presets** | Save your whole Home Screen — layout **and** the applied theme — under a name, then switch back to any saved look anytime. |
| **Wallpapers** | Browse an animated wallpaper catalogue with live GIF previews, category tabs (Community / Apple), and sorting (Featured, Name, Newest, Contest winners). Add the ones you like, then apply the PosterBoard `.tendies` packs. Paste your own JSON feed too. |
| **Passcode Theme** | Replace the Lock Screen passcode key artwork from a ZIP / `.passthm` set or an online passcode-theme repo. Remembers your selected theme, with automatic backup and one-tap restore. |
| **Configuration Profiles** | Edit the device restriction and supervision switches (the `allow*` keys in `UserSettings.plist` and `CloudConfigurationDetails.plist`) with search. Originals are backed up; UserSettings changes apply after a reboot. |
| **App Badges** | Set a custom number or text badge on any app, or clear all red badges at once. |
| **Status Bar** | Override carrier name (dual-SIM), signal bars, clock text, battery %, Wi-Fi, and hide system icons. One-tap restore. |
| **Camera** | Turn on hidden native Camera features (histogram, zoom PIP, shutter speed / white balance, dual video). |
| **System Tweaks** | A big set of hidden preference toggles, grouped: **Liquid Glass** (glass dock, specular highlights, buttons, Lock Screen), **Animations** (icon fly-in), **Display** (external high refresh rate & VRR), **Safari** (unlimited tabs, auto dark mode), **Clipboard**, **Accessibility** (Music Haptics, Back Tap, AssistiveTouch), **Writing Direction** (force RTL / LTR), **AirDrop** (keep on Everyone), Dynamic Island, Lock Screen, Power, Date & Time, plus an **Experimental** group of iOS 27.3 keys you can try on any version. |
| **Call Recording Tones** | Silence the call-recording start/stop beeps, with backup and restore. |
| **Wallet Card Face** | Replace the artwork on your Wallet passes, with backup history and restore. |
| **Shortcuts & Control Center** | Siri Shortcuts and Control Center buttons for clearing badges and refreshing SpringBoard. |
| **Settings** | Switch between glass or colored tool icons, and change the app language — **English · العربية · 简体中文 · 繁體中文 · 日本語**. |

## Install

1. Download the IPA from [Releases](https://github.com/Mikasa-san/Samae/releases/latest) and sideload it (SideStore, AltStore, LiveContainer, or your own signing). No pairing file needed.
2. On launch Samae automatically mints an MCM class-7 sandbox token for the MobileGestalt cache (`MCMExploit.swift`, ported from `main.swift`). That token is process-wide and lets the app read and write under `/private/var/containers/Shared/SystemGroup/systemgroup.com.apple.mobilegestaltcache/Library/Caches`.
3. For the other tools, open **Tools → Access → Set Up Access** and pick any folder under **On My iPhone** (in Files). Only the folder's access token is used; its contents are never read.

> The MCM token needs `com.apple.security.application-groups` in the signed entitlements (`group.com.hitori.samae` in `Samae.entitlements`); the provisioning profile must grant that group. If no app group is available the app falls back to its own container, and then to the blobswap/hotd0g routes.
>
> MCM class-7 tokens are only issued for **MCM container paths** (the MobileGestalt SystemGroup cache, app data containers, app groups). It cannot replace the SiriActionsd route for raw paths such as `/private/var/mobile/Library`; those tools still require a signature whose `application-identifier` matches the bundle ID (or a wildcard profile). Samae now only tries MCM for container paths.

> When self-signing, make sure the app's Bundle ID matches your provisioning profile (or use a wildcard profile).

## Troubleshooting

| Problem | Try this |
| --- | --- |
| A System Tweak didn't take effect | Apply it, open **Settings → Accessibility → Motion**, turn **Reduce Motion** on then off, then **reboot** your device. |
| "Set Up Access" / folder keeps getting rejected | Pick a folder under **On My iPhone** in the Files app — not iCloud Drive or a third-party provider. |
| Helper service refuses the connection (4097) / "Could not obtain access" | The build's signed `application-identifier` belongs to a different app than the bundle ID (`Settings → Access` shows the mismatch). Re-sign with a provisioning profile whose App ID matches `com.hitori.samae`, or a wildcard profile. The MCM token only covers MCM container paths such as the MobileGestalt cache. |
| A custom icon shows up next to the original (duplicate) | Keep **Auto-hide original** on, then **Refresh SpringBoard** or reboot. Icons are only applied to apps you have installed. |
| I want my original icons back | **Custom App Icons → Restore All & Original Layout**, or **Restore icon layout from backup**. |
| The app is stuck in the wrong language | **Settings → Language**, choose a language, then quit and reopen the app. |
| A change didn't stick after Apply | Reboot the device — some keys are only picked up on a fresh boot. |
| A Configuration Profiles switch didn't change anything | **UserSettings** changes only apply after a full **reboot**. If you want the original state back, use **Restore original** in that editor. |
| A wallpaper preview won't animate / the page feels heavy | Turn off **Animate previews** from the **⋯** menu in the wallpaper browser. |
| Anything else | [Open an issue on GitHub](https://github.com/Mikasa-san/Samae/issues). |

## Support

- **Donate:** [paypal.me/hitoris](https://www.paypal.me/hitoris) — optional and always appreciated.
- **Report a bug / request a feature:** [GitHub Issues](https://github.com/Mikasa-san/Samae/issues)
- **Chat & updates:** [Discord](https://discord.gg/RXvDMtuXsD)

## Credits

- [huami1314 — Facet (base project)](https://github.com/huami1314/Facet)
- [lostfnm / Simon Münch — hotd0g](https://github.com/lostfnm/hotd0g)
- [rooootdev — blobswap](https://github.com/rooootdev/blobswap)
- MCM class-7 part-path sandbox escape PoC (`main.swift`) — adapted into `MCMExploit.swift`
- [rooootdev — NeoSpring](https://github.com/rooootdev/neospring)
- [LinkPass888 — AirBeep](https://github.com/LinkPass888/AirBeep)
- [leminlimez — Nugget](https://github.com/leminlimez/Nugget)

## License

Released under the **GNU GPL v3**. See [LICENSE](LICENSE).
