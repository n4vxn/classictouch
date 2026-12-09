# Device support

ClassicTouch ships two packages with very different reach. Read this before
installing either one on anything other than an iPod touch 1G.

- **ClassicTouch (App + Overlay) `.deb`** is a normal app plus a MobileSubstrate
  overlay. It is built for 32-bit `armv6` / `armv7` iPods on iOS 3.1–6.1.6 and
  can be installed on any jailbroken, rootful iPod touch in that range with
  MobileSubstrate. Only the iPod touch 1G on iPhone OS 3.1.3 has been tested.
- **ClassicTouch Shell `.deb`** is not a generic drop-in. It replaces the
  SpringBoard launchd job and needs a shell backend for each OS family. Only the
  iPod touch 1G on iPhone OS 3.1.3 is implemented and tested; other targets must
  be ported and validated first.

## Status definitions

| Status | Meaning |
|---|---|
| **Tested** | Run on real hardware by the maintainers. Supported. |
| **Experimental** | The package is built for the target and may run, but the combination has not been validated. No support promise; keep a recovery path. |
| **Not ready** | The required backend is missing or a stub. It will fail safely (or refuse to activate), but it will not work yet. |
| **Unsupported** | Deliberately blocked or outside the project's scope. |

## ClassicTouch (App + Overlay)

| Device | Identifier | SoC / arch | iOS versions in scope | Status |
|---|---|---|---|---|
| iPod touch 1G | `iPod1,1` | S5L8900 / `armv6` | 3.1.3 (last supported) | **Tested** on 3.1.3 |
| iPod touch 2G | `iPod2,1` | S5L8720 / `armv6` | 3.1.3 – 4.2.1 | **Experimental** |
| iPod touch 3G | `iPod3,1` | S5L8922 / `armv7` | 3.1.3 – 5.1.1 | **Experimental** |
| iPod touch 4G | `iPod4,1` | A4 / `armv7` | 4.1 – 6.1.6 | **Experimental** |
| iPod touch 5G | `iPod5,1` | A5 / `armv7` | 6.0 – 6.1.3 | **Experimental** |
| iPod touch 6G / 7G | `iPod7,1` / `iPod9,1` | `arm64` | 8.4+ / 12.3+ | **Unsupported** (`arm64`, iOS 7+) |

Requirements: jailbroken, rootful, 32-bit iPod touch, MobileSubstrate installed,
iOS 3.1 or later. The package target is `-miphoneos-version-min=3.1.3`, so 3.1.3
is the practical minimum. iPhone and iPad are not targeted.

The iOS 6.1.6 build exists only for the iPhone 3GS and iPod touch 4G; the iPod
touch 5G stops at 6.1.3. The app package itself has no upper iOS dependency, but
iOS 7+ and `arm64` are outside the project.

## ClassicTouch Shell

The shell package also has a packaging gate (`Depends: firmware (<< 4.0)`) and
an activation gate (`classictouch-shell-enable` refuses other hardware/iOS
versions). On iOS 4+ installs need `dpkg -i --force-depends`; on non-1G devices
activation needs `--force`. Both are for **testing only** until the target is
validated and added to the gates.

| Device | iOS | Arch | Shell backend | Status |
|---|---|---|---|---|
| iPod touch 1G | 3.1.3 | `armv6` | `IPCShellHost3` | **Tested** |
| iPod touch 2G | 3.1.3 – 4.2.1 | `armv6` | `IPCShellHost3` (legacy path) | **Experimental**, untested |
| iPod touch 3G | 3.1.3 – 5.1.1 | `armv7` | `IPCShellHost3` (legacy path) | **Experimental**, untested |
| iPod touch 4G | 4.x – 5.x | `armv7` | `IPCShellHost3` (legacy path) | **Experimental**, untested |
| iPod touch 4G | 6.1.6 | `armv7` | `IPCShellHost6` (stub) | **Not ready** |
| iPod touch 5G | 6.0 – 6.1.3 | `armv7` | `IPCShellHost6` (stub) | **Not ready** |
| iPhone / iPad | any | — | — | **Unsupported** |

Why the split:

- **iOS 3, 4 and 5** still let SpringBoard own the HID event system, render
  server and display/backlight. `IPCShellHost3` is the legacy host for that
  model. It is only validated against the 3.1.3 SpringBoard, so iOS 4/5 need
  per-version reverse engineering and testing.
- **iOS 6 introduced `backboardd`**, which takes over hardware events, screen
  dimming/backlight and app lifecycle. SpringBoard becomes a client of
  `BackBoardServices`. `IPCShellHost6` is intentionally a stub until it is
  implemented and verified on a 4G; the shell must not advertise HID or render
  server names owned by `backboardd`.
- **iOS 7+ and `arm64`** are outside the project's 32-bit, legacy-SpringBoard
  design and are not supported.

## Identify your device

On the device, over SSH:

```sh
sysctl -n hw.machine
sysctl -n hw.model
grep -A1 '<key>ProductVersion</key>' /System/Library/CoreServices/SystemVersion.plist
```

`hw.machine` / `hw.model` normally reports the board or product identifier
(`iPod1,1`, `N45AP`, `iPod4,1`, …). The product version is the iOS version.
You can also read **Settings → General → About → Model** and **Version**.

Architecture follows the device, not the iOS version:

| Devices | Architecture |
|---|---|
| iPod touch 1G, 2G | `armv6` |
| iPod touch 3G, 4G, 5G | `armv7` |
| iPod touch 6G, 7G | `arm64` |

## Jailbreak / prerequisites (reference only)

These are old tools and old iTunes versions. Use archived copies and your own
restore path; they are not bundled or endorsed here.

| Target | Common untethered tool | Notes |
|---|---|---|
| iPod touch 1G, 3.1.3 | redsn0w 0.9.x | S5L8900 path; point it at the 3.1.2 IPSW |
| iPod touch 2G, 4.2.1 | greenpois0n RC5 | Supports MB and MC models; redsn0w/sn0wbreeze also used |
| iPod touch 3G, 5.1.1 | Absinthe 2.0.4 or redsn0w 0.9.12b2 | `armv7` |
| iPod touch 4G, 6.1.6 | p0sixspwn 1.0.8 | Covers 6.1.3–6.1.6; some guides combine redsn0w + p0sixspwn |
| iPod touch 5G, 6.1.3 | p0sixspwn | The 5G has no 6.1.6 build |

Install **Cydia**, **OpenSSH** and (for the app/overlay package)
**MobileSubstrate** afterwards.

## Testing other targets

Do not enable the shell on a primary device. The test procedure, recovery
drill, logging, and porting checklist are in
[Porting and testing support](PORTING.md).

## Sources

Device and OS facts:

- [The Apple Wiki — iPod touch models](https://theapplewiki.com/wiki/Models/iPod_touch)
- [iOS Ref — iOS version by device](https://iosref.com/ios)
- [Apple — iOS 6.1.6 security content](https://support.apple.com/en-us/103607)
- [The Apple Wiki — backboardd](https://theapplewiki.com/wiki/Backboardd)
- [The Apple Wiki — BackBoardServices.framework](https://theapplewiki.com/wiki/Dev:BackBoardServices.framework)
- [The Apple Wiki — SpringBoard.app](https://theapplewiki.com/wiki/Dev:SpringBoard.app)

Jailbreak references:

- [The Apple Wiki — redsn0w](https://theapplewiki.com/wiki/Redsn0w)
- [p0sixspwn 1.0.8 / iOS 6.1.6](https://www.idownloadblog.com/2014/02/24/p0sixspwn-updated-to-jailbreak-ios-6-1-6/)
