# ClassicTouch

Native Objective-C iPod Classic UI for jailbroken iPod touch devices. Ships as both a standalone app (`/Applications/ClassicTouch.app`) and a MobileSubstrate SpringBoard overlay (`ClassicTouchSB.dylib`).

## Compatibility

- Tested on **iPod touch 1G (`iPod1,1`)** running **iPhone OS 3.1.3**.
- Untested on other models, though it might work on other 32-bit iPod touch devices: builds a fat `armv6` + `armv7` Mach-O targeting `-miphoneos-version-min=3.1.3`, maps `iPod1,1`–`iPod5,1` in `IPCDeviceProfile` (with manual `@2x` asset loading), and uses pre-iOS 7 SpringBoard hooks (`SBAwayController`, `SBStatusBarController`, `SBIconList*`).
- Stock installs require a jailbroken device with `mobilesubstrate` (`firmware >= 3.0`, `CADisplayLink` requires 3.1+). ClassicOS images inject the dylib through SpringBoard's launchd job instead and do not need MobileSubstrate.

## Install

Package output is `build/com.n4vxn.classictouch_1.0_iphoneos-arm.deb` (built with `make deb`). Ensure MobileSubstrate is already installed on the device.

**SSH + dpkg:**

```sh
scp build/com.n4vxn.classictouch_1.0_iphoneos-arm.deb root@<device-ip>:/tmp/
ssh root@<device-ip> "dpkg -i /tmp/com.n4vxn.classictouch_1.0_iphoneos-arm.deb && killall SpringBoard"
```

**On-device / USB alternatives:**

- Copy the `.deb` to the device and install via **iFile** -> Installer, then respring.
- Drop the `.deb` into `/var/root/Media/Cydia/AutoInstall/` over AFC/SSH and reboot.

Installed paths:

- `/Applications/ClassicTouch.app`
- `/Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib` and `ClassicTouchSB.plist`
- `/Library/ClassicTouch/Classic/`
- `/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist`

On respring, the overlay takes over SpringBoard when `Enabled` is `true` in `com.n4vxn.classictouch.plist`. Use **Settings -> Exit to SpringBoard** inside the UI to tear down the overlay, or set `Enabled` to `false` and respring.

## Build

Requires the iPhone OS 3.1.3 SDK at `work/sdk/iPhoneOS3.1.3.sdk` (override with `IPC_SDK`), `clang`, and `ldid` (if signing).

```sh
make app                # compile fat armv6 + armv7 app and dylib
make assets             # render theme PNGs from assets/svg (rsvg-convert or sips)
make deb                # build build/com.n4vxn.classictouch_1.0_iphoneos-arm.deb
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
