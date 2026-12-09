# ClassicTouch

**ClassicTouch** brings a native Objective-C iPod Classic Click Wheel UI to jailbroken legacy iPod touch devices.

Run it safely as a standalone app/overlay, or install **ClassicTouch Shell** to boot straight into the iPod Classic interface instead of stock SpringBoard (with stock iOS kept on disk as a recovery path).

## What it does
- **iPod Classic UI**: Click Wheel navigation, Cover Flow, Now Playing, Music library, and Classic themes running natively on old hardware.
- **Two reversible modes**: run it as a normal app + SpringBoard overlay, or replace SpringBoard completely with **ClassicTouch Shell**.
- **Hardware controls**: Home acts as `MENU` (long-press returns home), Power blanks/wakes the screen (hold `2.5s` for power menu), plus volume buttons where supported.
- **Built-in safety net**: **ClassicTouch Shell** installs disabled until activated, keeps stock SpringBoard intact, and uses a root watchdog that falls back to stock iOS if the UI fails to start or hangs.

## Supported devices

### ClassicTouch (App + Overlay `.deb`)
- **Tested on real hardware:** `iPod touch 1G` (`iPod1,1`) on **iPhone OS 3.1.3** (jailbroken, MobileSubstrate installed).
- **Experimental (built for, not yet tested on hardware):** Jailbroken 32-bit rootful iPods on **`iOS 3.1 – 6.1.6`** (`armv6` / `armv7`, `iPod touch 2G – 5G`) with MobileSubstrate.
- **Not supported:** Non-jailbroken devices, `iOS 1.x – 3.0`, `iOS 7+`, `arm64`, or rootless jailbreaks.

### ClassicTouch Shell (`.deb`)
- **Tested on real hardware:** **`iPod touch 1G` (`iPod1,1`) on `iPhone OS 3.1.3` only.**
- **Experimental / Not ready:** Other iOS versions (`iOS 4–6`, where `IPCShellHost6` is still a stub) and other devices are untested (`classictouch-shell-enable` blocks other targets unless `--force` is passed for testing).
- **Not supported:** Non-jailbroken devices, `iOS 1.x – 3.0`, `iOS 7+`, `arm64`, or rootless jailbreaks.

## Quick start (Install)

Download the `.deb` you want from the **[Releases](https://github.com/n4vxn/classictouch/releases)** page (or build from source below).

> **Requirements:** Jailbroken device with **OpenSSH** (for SSH install) or **iFile** (for on-device install). **ClassicTouch (App + Overlay)** also requires **MobileSubstrate** from Cydia. Do not enable the overlay and Shell at the same time.

### ClassicTouch (App + Overlay)
Install `com.n4vxn.classictouch_1.0_iphoneos-arm.deb`:

- **On-device (iFile):** Tap the `.deb` in **iFile → Installer**, then respring.
- **SSH (`OpenSSH`):**
  ```sh
  scp com.n4vxn.classictouch_1.0_iphoneos-arm.deb root@<device-ip>:/tmp/
  ssh root@<device-ip> "dpkg -i /tmp/com.n4vxn.classictouch_1.0_iphoneos-arm.deb && killall SpringBoard"
  ```

To switch the overlay off and return to stock SpringBoard: open **Settings → Exit to SpringBoard** inside ClassicTouch.

### ClassicTouch Shell (Replaces SpringBoard)
1. Install `com.n4vxn.classictouch.shell_1.0_iphoneos-arm.deb` via iFile or SSH:
   ```sh
   scp com.n4vxn.classictouch.shell_1.0_iphoneos-arm.deb root@<device-ip>:/tmp/
   ssh root@<device-ip> "dpkg -i /tmp/com.n4vxn.classictouch.shell_1.0_iphoneos-arm.deb"
   ```
   *(Installs disabled by default so stock SpringBoard stays active until you enable it.)*
2. Activate over SSH:
   ```sh
   ssh root@<device-ip> /usr/libexec/classictouch-shell-enable
   ```
3. **Switch back without SSH:** in ClassicTouch Shell, open **Settings → Exit to Stock iOS**. This restores stock SpringBoard and the stock apps. To return to the shell later, open **ClassicTouch Return** and tap **Return to Shell** (or, if the full app is installed, open **ClassicTouch → Settings → Return to Shell**).

## Useful commands (Shell)
```sh
/usr/libexec/classictouch-shell-enable        # activate ClassicTouch Shell (--force to test other targets)
/usr/libexec/classictouch-shell-disable       # return to stock SpringBoard (always safe to run)
/usr/libexec/classictouch-shell-switch stock  # restore stock apps + SpringBoard temporarily
/usr/libexec/classictouch-shell-switch shell  # switch back to ClassicTouch Shell
```

**Uninstall:**
```sh
dpkg -r com.n4vxn.classictouch
dpkg -r com.n4vxn.classictouch.shell
```

## Build from source
Requires macOS with the **iPhone OS 3.1.3 SDK** at `work/sdk/iPhoneOS3.1.3.sdk` (or `IPC_SDK`), `clang`, and `ldid`:

```sh
make app                # compile fat armv6 + armv7 app and overlay dylib
make assets             # render theme PNGs from assets/svg (rsvg-convert or sips)
make deb                # build ClassicTouch .deb
make deb-shell          # build ClassicTouch Shell .deb
./scripts/verify_v1.sh  # check archs, frameworks, signatures, and bundle layout
```

Restrict architectures with `IPC_ARCHS`, e.g. `IPC_ARCHS=armv6 make app`.

## Debug logging
Off by default. To write logs to `/tmp/classictouch.log` (256 KiB cap), run:
```sh
touch /var/mobile/Library/ClassicTouch/debug
```
and relaunch the UI. Remove the file to turn logging off.

## Documentation
- [Architecture & module map](docs/ARCHITECTURE.md)
- [ClassicTouch Shell reverse engineering notes](docs/classictouch-shell-RE.md)
