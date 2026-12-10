# ClassicTouch (App + Overlay) — Installation guide

ClassicTouch is the standalone app plus a MobileSubstrate overlay. Stock
SpringBoard keeps running; the overlay draws the ClassicTouch UI on top of it
when enabled. This is the non-destructive way to run ClassicTouch: nothing in
the boot path, stock apps or system daemons is changed.

If you want ClassicTouch to replace SpringBoard entirely, use
[ClassicTouch Shell](INSTALL-SHELL.md) instead. Do not enable both at once.

## What the package installs

| Path | Purpose |
|---|---|
| `/Applications/ClassicTouch.app` | Standalone app and home-screen icon |
| `/Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib` | SpringBoard overlay |
| `/Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist` | MobileSubstrate filter |
| `/Library/ClassicTouch/Classic/` | Classic theme, sounds and image assets |
| `/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist` | Settings (`Enabled`, input mode, click sound) |

The package name is `com.n4vxn.classictouch`; the `.deb` is
`com.n4vxn.classictouch_1.0_iphoneos-arm.deb`.

## Requirements

- **Tested:** iPod touch 1G (`iPod1,1`) on iPhone OS 3.1.3, jailbroken, with
  **MobileSubstrate** installed.
- **Experimental:** other jailbroken 32-bit rootful iPods on iOS 3.1–6.1.6
  (`armv6` / `armv7`, iPod touch 2G–5G) with MobileSubstrate.
- **Not supported:** non-jailbroken devices, iOS 1.x–3.0, iOS 7+, `arm64`, or
  rootless jailbreaks.

See the [device support matrix](DEVICE-SUPPORT.md) for the full list and what
each status means.
- **iFile** or **OpenSSH** for the install itself.

## Before you install

- Install **MobileSubstrate** from Cydia first. Without it, the dylib is not
  loaded and the overlay will not appear.
- Set a root password if you use SSH. The default is `alpine`.
- If **ClassicTouch Shell** is already installed, the package installer will
  keep the overlay disabled (`.dylib.off` / `.plist.off`) because the shell app
  also uses the `com.apple.springboard` bundle id. This is intentional. The
  standalone app still runs.

## Install

### With iFile

1. Copy `com.n4vxn.classictouch_1.0_iphoneos-arm.deb` to the device.
2. Open it in **iFile → Installer** and install.
3. Respring the device (or run `killall SpringBoard` over SSH).

### Over SSH

```sh
scp com.n4vxn.classictouch_1.0_iphoneos-arm.deb root@<device-ip>:/tmp/
ssh root@<device-ip> \
  "dpkg -i /tmp/com.n4vxn.classictouch_1.0_iphoneos-arm.deb && killall SpringBoard"
```

If you built from source, the file is at
`build/com.n4vxn.classictouch_1.0_iphoneos-arm.deb`.

## First launch

After the respring, stock SpringBoard starts and MobileSubstrate loads the
overlay. The ClassicTouch UI replaces the SpringBoard home screen while
`Enabled` is `true` in
`/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist`.

If the overlay does not appear, see [Troubleshooting](#troubleshooting).

## Using it

- **Home** acts as `MENU`; hold it to return to the root menu.
- **Power** is handled by stock iOS in this mode (lock/wake).
- **Settings → Exit to SpringBoard** switches the overlay off and returns you to
  the normal SpringBoard home screen.
- **Settings → Return to Shell** appears only when the ClassicTouch Shell package
  is installed. It asks the supervisor to switch back to the shell.

## Update

Install the new `.deb` the same way and respring:

```sh
dpkg -i /tmp/com.n4vxn.classictouch_<version>_iphoneos-arm.deb
killall SpringBoard
```

Upgrades preserve both the live preference file and the current mode. The
package ships only a defaults template and `postinst` copies it when no
preferences exist yet, so customised settings survive every update.

The overlay is enabled or left disabled automatically to match the active
SpringBoard: while ClassicTouch Shell is running it stays `.off`, and when the
shell is installed-but-inactive or absent it is restored. No manual file
renaming is needed across updates.

## Uninstall

```sh
dpkg -r com.n4vxn.classictouch
killall SpringBoard
```

Package files are removed. Settings in
`/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist` are user data and
are kept on `dpkg -r`; use `dpkg --purge com.n4vxn.classictouch` to clear them.
If the installer had renamed the overlay to `.off` (because ClassicTouch Shell
was installed), the `.off` files can be left in place. Remove them only after ClassicTouch Shell is
also uninstalled, otherwise MobileSubstrate could inject the overlay into the
shell:

```sh
rm -f /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib.off
rm -f /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist.off
```

## Troubleshooting

| Problem | What to check |
|---|---|
| Overlay does not appear | MobileSubstrate is installed; `/Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib` exists and does not end in `.off`; `Enabled` is `true` in `com.n4vxn.classictouch.plist`; respring again. |
| App/overlay crashes or safe mode | Confirm the iOS version and architecture; check `/tmp/classictouch.log` with debug logging enabled; remove the package to return to stock SpringBoard. |
| Overlay is disabled after install | ClassicTouch Shell is installed. The overlay cannot run alongside it; use the shell UI or remove the shell package. |
| “Return to Shell” row is missing | The shell marker `/Library/ClassicTouch/shell` is not present; install the shell package to use it. |
| Settings lost | The preference plist was removed with the package. Reinstall and reconfigure. |

Enable verbose app logging with:

```sh
touch /var/mobile/Library/ClassicTouch/debug
killall SpringBoard
```

Logs go to `/tmp/classictouch.log`. Remove the file to disable logging.

## Recovery

This package does not modify the boot path. Stock SpringBoard is always the
system UI; the overlay is a MobileSubstrate dylib. If it fails, MobileSubstrate
safe mode or a respring restores the stock SpringBoard. The package can also be
removed over SSH with `dpkg -r` even when the overlay is not visible.
