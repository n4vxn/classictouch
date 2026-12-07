# ClassicOS Stage 1

ClassicOS is a minimal, appliance-style iPhone OS 3.1.3 firmware for the iPod
touch 1G (`iPod1,1`). It keeps only what is needed to boot, play music, sync
with iTunes over USB, and host the ClassicTouch interface.

Stage 1 still runs SpringBoard underneath, but only as a headless hardware
host: sleep/wake, backlight and auto-lock, hardware volume, battery/charging,
and the MediaPlayer/mediaserverd lifecycle. `ClassicTouchSB.dylib` owns the UI
from the first frame. Replacing SpringBoard outright is Stage 2.

This directory contains only the builder: scripts, manifests, public firmware
keys, plists and the small xpwn patch files. It does **not** contain an IPSW,
DMG, root filesystem, Apple app, or any other Apple binary. You supply the
stock firmware.

## Layout

```
classicos/
  README.md
  keys/iPod1,1_7E18.json     public rootfs/ramdisk/kernel/iBoot keys
  patches/iPod1,1_3.1.3_7E18/
                             xpwn boot-chain and ASR patches
  manifests/                 declarative strip and keep lists
  payload/                   fstab, preferences and the ClassicOS marker
  scripts/build_classicos.sh main pipeline
  scripts/verify_classicos.sh staged-rootfs/IPSW checks
```

## Requirements

- macOS with `hdiutil`, `zip`, `unzip`, `python3` and Xcode command line tools.
- A stock `iPod1,1_3.1.3_7E18_Restore.ipsw`.
- [Legacy-iOS-Kit](https://github.com/LukeZGD/Legacy-iOS-Kit) for its `ipsw`
  tool and xpwn patch bundle. The default path is `work/Legacy-iOS-Kit`.
- `ldid` on `PATH` (used by `scripts/build_v1.sh` to pseudo-sign the app and
  dylib).

The stock IPSW is expected at
`work/touch313/iPod1,1_3.1.3_7E18_Restore.ipsw`. Override it with
`IPC_STOCK_IPSW`, and the kit location with `LEGACY_KIT`.

## Build

```sh
# Build the app/dylib and the custom IPSW.
make classicos

# Or call the pipeline directly.
./classicos/scripts/build_classicos.sh
```

Output:

```
build/classicos/iPod1,1_3.1.3_7E18_ClassicOS.ipsw
```

Useful environment variables:

| Variable | Meaning |
| --- | --- |
| `IPC_STOCK_IPSW` | Path to the stock 3.1.3 IPSW |
| `LEGACY_KIT` | Path to Legacy-iOS-Kit |
| `CLASSICOS_OUT` | Output IPSW path |
| `CLASSICOS_WORK` | Intermediate directory (default `build/classicos/work`) |
| `CLASSICOS_SKIP_APP=1` | Reuse the existing `build/ClassicTouch.app` |
| `CLASSICOS_VERIFY=0` | Skip the verification pass |
| `CLASSICOS_CLEAN=1` | Delete intermediates when finished |
| `CLASSICOS_ROOTFS_SIZE_ADD` | MB added to the system partition (default 500) |

The pipeline:

1. Builds `ClassicTouch.app` and `ClassicTouchSB.dylib`.
2. Uses Legacy-iOS-Kit's xpwn `ipsw` tool with the checked-in patches to patch
   iBSS/iBoot/LLB/WTF/kernelcache, patch ASR, expand the system partition and
   write an unencrypted root filesystem.
3. Mounts that root filesystem read-write and applies the strip manifests.
4. Injects the app, the dylib, preferences, the ClassicOS marker and a
   writable fstab.
5. Adds `DYLD_INSERT_LIBRARIES` to SpringBoard's launchd job so the dylib loads
   without MobileSubstrate, and lowers `ThrottleInterval` so a ClassicOS
   restart feels like a respring.
6. Rebuilds the root filesystem, replaces it in the IPSW and verifies the
   result.

## Flash

1. Put the iPod in DFU mode.
2. Run Legacy-iOS-Kit.
3. Choose **Restore/Downgrade → Other (Custom IPSW)**.
4. Select `build/classicos/iPod1,1_3.1.3_7E18_ClassicOS.ipsw`.
5. Let the kit send the patched iBSS and restore with `idevicerestore -c`.

Do not restore this IPSW with stock iTunes; it needs the kit's custom restore
path because the boot chain and ASR are patched.

## Verify

```sh
make classicos-verify
# or
./classicos/scripts/verify_classicos.sh build/classicos/iPod1,1_3.1.3_7E18_ClassicOS.ipsw
```

The verifier mounts the staged root filesystem and checks:

- boot, lockdownd/AFC sync, media, Wi-Fi and SpringBoard binaries;
- MediaPlayer, MusicLibrary, Celestial and AudioToolbox frameworks;
- the injected app, dylib, theme, sounds, preferences and marker;
- the SpringBoard launchd environment entry;
- a writable root fstab;
- that every stripped app and daemon is gone;
- that the root filesystem is unencrypted and the IPSW has the expected boot
  images and `Restore.plist`.

## Boot behaviour

The tweak is injected by SpringBoard's own launchd job, so it is present before
SpringBoard starts. `IPCTweak` hooks `SpringBoard -applicationDidFinishLaunching:`
and the `SBAwayController` lock methods directly; the old 1.2-second delay is
gone. Stock chrome and the lock screen are hidden before the ClassicOS window
is created, so the device goes from the Apple logo to ClassicTouch without a
home-screen or lock-screen flash.

The Home button is remapped to MENU (tap) and "return to root" (hold). Sleep
and wake are left to SpringBoard's hardware host, but the lock screen is
suppressed and the overlay is re-keyed on `UIApplicationDidBecomeActiveNotification`.
Exit resprings SpringBoard with a one-second throttle, which returns to
ClassicTouch instead of an empty home screen.

## What is kept

- **Boot/system:** `launchd`, `configd`, `notifyd`, `syslogd`, `securityd`,
  `amfid`, `mtmergeprops`, `psctl`.
- **USB/iTunes sync:** `lockdownd`, `afcd`, `itdbprepserver`, `installd`,
  `iapd`, `accessoryd`, MobileSync/ITSync frameworks.
- **Audio:** `mediaserverd`, `fairplayd`, MediaPlayer, MusicLibrary, Celestial,
  AudioToolbox.
- **UI host:** SpringBoard, its status bar and icon classes (hidden), the
  backlight/auto-lock/idle timer and hardware button handling.
- **Apps:** `MobileMusicPlayer.app` as a fallback player and `Preferences.app`
  for Wi-Fi setup.

## What is stripped

- Safari, Mail, Maps, YouTube, App Store, Photos, Notes, Stocks, Weather,
  Calculator, Contacts, Calendar, Clock, DemoApp, Web/WebSheet and the iTunes
  Store app.
- Push, Exchange/CalDAV, MobileMe, Spotlight, VPN, crash reporters, diagnostics,
  accessory sharing, photo/PTP, SMB, location and store daemons.
- Wallpapers, ringtones, printers, browser plug-ins and man pages.
- Non-English localizations in SpringBoard, Preferences and Music.

Edit the files in `manifests/` to change this; the builder does not hard-code
app or daemon names.

## On-device checks

1. Boot: Apple logo → ClassicTouch, with no home screen or lock screen flash.
2. Play a song, then sleep and wake with the power button. ClassicTouch should
   return without an iOS lock screen.
3. Press Home: it should behave like MENU (back/close). Hold Home: return to
   the root menu.
4. Connect to a computer: iTunes should see the device and sync music.
5. Settings → Restart ClassicOS should respring back into ClassicTouch.
6. Open Preferences if Wi-Fi is needed; there is no Safari or App Store.

## Notes and limits

- This is Stage 1. SpringBoard remains the hardware host; the stock home screen
  is hidden, not removed.
- The iPod touch has no baseband or activation requirement, so no hacktivation
  is needed. `lockdownd`, `afcd` and the sync frameworks are kept for iTunes
  pairing and USB sync.
- There is no MobileSubstrate, Cydia, OpenSSH or apt in the image. Use the
  patched boot chain and the kit's custom restore only.
- The public firmware keys in `keys/` are metadata, not Apple code.
- The patch files in `patches/` are small diffs generated from the public
  Legacy-iOS-Kit patch bundle. They are not Apple binaries; see that project's
  license for the patch terms.
- If you change the app's bundle identifier or install paths, update
  `scripts/build_classicos.sh`, `payload/` and the verifier together.
