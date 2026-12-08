# ClassicTouch / ClassicOS

Native Objective-C iPod Classic UI for jailbroken iPod touch devices. The
repository builds two packages:

1. **ClassicTouch** (`com.n4vxn.classictouch`) — the standalone app plus a
   MobileSubstrate SpringBoard overlay (`ClassicTouchSB.dylib`).
2. **ClassicOS Stage 2** (`com.n4vxn.classicos`) — the reversible converter that
   makes ClassicTouch the launchd `com.apple.SpringBoard` shell, with stock
   SpringBoard kept as the recovery path.

See [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) for the module map, boot
and input flows, safety/recovery contract, build/packaging details, and the
guide to adding new iPod models or OS backends.

## Compatibility

- **Supported target:** iPod touch 1G (`iPod1,1`) on **iPhone OS 3.1.3**
  (build `7E18`).
- The Stage 2 shell is only implemented for the 3.1.3 SpringBoard host. The
  iOS 4/6 backend (`IPCShellHost6`) is still a stub that returns `NO`, so do
  not activate Stage 2 on other firmware.
- The Stage 1 overlay builds a fat `armv6` + `armv7` Mach-O targeting
  `-miphoneos-version-min=3.1.3`, maps `iPod1,1`–`iPod5,1` in
  `IPCDeviceProfile` (with manual `@2x` asset loading), and is untested on
  other 32-bit iPods.
- Both packages require `firmware >= 3.1` (`CADisplayLink`). The Stage 1
  overlay also requires `mobilesubstrate`; Stage 2 injects nothing through
  MobileSubstrate.

## Install: ClassicTouch (Stage 1 overlay)

Package output is `build/com.n4vxn.classictouch_1.0_iphoneos-arm.deb` (built
with `make deb`). Ensure MobileSubstrate is already installed.

**SSH + dpkg:**

```sh
scp build/com.n4vxn.classictouch_1.0_iphoneos-arm.deb root@<device-ip>:/tmp/
ssh root@<device-ip> "dpkg -i /tmp/com.n4vxn.classictouch_1.0_iphoneos-arm.deb && killall SpringBoard"
```

**On-device / USB alternatives:**

- Copy the `.deb` to the device and install via **iFile** -> Installer, then
  respring.
- Drop the `.deb` into `/var/root/Media/Cydia/AutoInstall/` over AFC/SSH and
  reboot.

Installed paths:

- `/Applications/ClassicTouch.app`
- `/Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib` and `ClassicTouchSB.plist`
- `/Library/ClassicTouch/Classic/`
- `/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist`

On respring, the overlay takes over SpringBoard when `Enabled` is `true` in
`com.n4vxn.classictouch.plist`. Use **Settings -> Exit to SpringBoard** inside
the UI to tear down the overlay, or set `Enabled` to `false` and respring.

> If the Stage 2 shell is installed, the ClassicTouch package keeps the overlay
> disabled automatically (`.plist.off`/`.dylib.off`). Both UIs cannot share the
> `com.apple.springboard` bundle id.

## Install: ClassicOS Stage 2 shell

Build after the app/dylib exist:

```sh
./scripts/build_v1.sh
./scripts/package_shell.sh     # or: make deb-shell
```

Output: `build/com.n4vxn.classicos_1.0_iphoneos-arm.deb`.

**Install over SSH:**

```sh
scp build/com.n4vxn.classicos_1.0_iphoneos-arm.deb root@<device-ip>:/tmp/
ssh root@<device-ip> "dpkg -i /tmp/com.n4vxn.classicos_1.0_iphoneos-arm.deb"
```

The package is deliberately **installed disabled**: it writes
`/Library/ClassicTouch/stage2.hold`, so stock SpringBoard keeps running. This
means a fresh install cannot leave the device without a UI.

**Activate / return to stock:**

```sh
ssh root@<device-ip> /usr/libexec/classicos-enable    # switch to ClassicTouch
ssh root@<device-ip> /usr/libexec/classicos-disable   # back to stock SpringBoard
```

`classicos-enable` refuses to activate on hardware/firmware other than
`iPod1,1` / iOS 3.x; append `--force` to override for testing.

**Switching without SSH:** inside ClassicTouch use **Settings -> Exit to Stock
iOS**. The root supervisor restores the real stock SpringBoard launchd job, so
Preferences/Cydia get their full set of services. To return, open the
ClassicTouch app from the stock home screen and choose **Settings -> Return to
ClassicOS**. The supervisor switches back automatically.

The shell Settings menu also provides **Restart ClassicOS** (clean relaunch),
**Standby** (auto-dim/off timeout), **Restart Device** and **Power Off**. A
short power-button press blanks/wakes the screen; a 2.5s hold opens the power
menu. The home button navigates back like MENU, with a long hold returning to
the root screen. Volume buttons are handled when the hardware has them.

Installed paths:

- `/Applications/ClassicTouchShell.app` (bundle id `com.apple.springboard`)
- `/usr/libexec/classicos-shell` (launcher used by the SpringBoard job)
- `/usr/libexec/classicos-enable`, `/usr/libexec/classicos-disable`
- `/usr/libexec/classicos-supervisor`
- `/Library/LaunchDaemons/com.n4vxn.classicos-supervisor.plist`
- `/Library/ClassicTouch/SpringBoard-shell.plist`
  (`SpringBoard.plist.stock` keeps the recovery job)
- `/Library/ClassicTouch/README.txt` (on-device activation notes)
- `/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist`
  (installed from a default template only when absent)

**Safety net:** a root supervisor watches the shell. It requires a health
marker after boot, expects a heartbeat every 5s, and falls back to the stock
SpringBoard job if the UI never starts or the main thread hangs. Intentional
restarts from `classicos-enable`/`classicos-disable` are not counted as
crashes. Logs: `/var/mobile/Library/ClassicTouch/supervisor.log`.

**Uninstall:**

```sh
ssh root@<device-ip> "dpkg -r com.n4vxn.classicos"
```

The stock SpringBoard binary and launchd job stay on disk as the recovery
path. `/usr/libexec/classicos-disable` is always safe to run.

## Debug logging

Diagnostics are **off by default** for release builds. To enable lifecycle,
library and button diagnostics, create:

```sh
touch /var/mobile/Library/ClassicTouch/debug
```

and relaunch the UI. Log output goes to `/tmp/classictouch.log` and is capped
at 256 KiB. Remove the file to return to silent operation.

## Build

Requires the iPhone OS 3.1.3 SDK at `work/sdk/iPhoneOS3.1.3.sdk` (override
with `IPC_SDK`), `clang`, and `ldid` (if signing).

```sh
make app                # compile fat armv6 + armv7 app and dylib
make assets             # render theme PNGs from assets/svg (rsvg-convert or sips)
make deb                # build the ClassicTouch (Stage 1) deb
make deb-shell          # build the ClassicOS (Stage 2) deb
./scripts/verify_v1.sh  # check archs, linked frameworks, signatures, bundle files
```

Restrict architectures with `IPC_ARCHS`, e.g. `IPC_ARCHS=armv6 make app`.

## ClassicOS firmware

`classicos/` builds a stripped, appliance-style iPhone OS 3.1.3 IPSW for the
iPod touch 1G. It keeps only boot, USB/iTunes sync, audio playback and a
headless SpringBoard host, and injects the ClassicTouch UI without
MobileSubstrate.

```sh
make classicos          # build build/classicos/iPod1,1_3.1.3_7E18_ClassicOS.ipsw
make classicos-verify   # mount the staged rootfs and check critical files
```

See [`classicos/README.md`](classicos/README.md) for the stock IPSW
requirements, the strip manifests, Legacy-iOS-Kit flashing steps and on-device
verification.
