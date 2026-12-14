# ClassicTouch

**ClassicTouch** is a native Objective-C recreation of the iPod Classic Click Wheel interface for jailbroken legacy iPod touch devices. It reads the music already on the device and presents it with the Classic menu, Cover Flow, Now Playing screen and click-wheel navigation.

It is shipped in two forms: **ClassicTouch** (an app plus a SpringBoard overlay) and **ClassicTouch Shell** (a replacement for stock SpringBoard itself).

## What ClassicTouch provides

- **iPod Classic UI**: click-wheel navigation, split menu with preview pane, Cover Flow, Now Playing, and a Classic silver theme.
- **Music library**: Songs, Artists, Albums and Playlists read from the on-device iTunes library, with album art.
- **Hardware controls**: Home acts as `MENU` (hold returns to the root menu), Power blanks/wakes the screen, and volume is handled on models that have volume buttons.
- **Settings**: Cover Flow appearance, click-wheel size and sensitivity, click sound, vibrate, split-screen mode, rescan library, and reset settings.
- **Shell-only additions**: brightness slider, standby timeout, Restart Shell, Exit to Stock iOS, Restart Device and Power Off, plus a power menu on a 2.5-second power hold.
- **Safety on the shell**: installs disabled, keeps stock SpringBoard on disk, and runs a root supervisor that falls back to stock iOS if the UI fails to start or stops responding.

## The two packages

### ClassicTouch (App + Overlay)
ClassicTouch installs as a normal app (`/Applications/ClassicTouch.app`) plus a MobileSubstrate dylib that draws the Classic UI over stock SpringBoard when enabled. Stock iOS remains the system: SpringBoard, the lock screen, daemons, stock apps and system power behavior are untouched. You can switch the overlay off and return to the normal SpringBoard home screen.

### ClassicTouch Shell
ClassicTouch Shell replaces the `com.apple.SpringBoard` launchd job, so the device boots straight into ClassicTouch instead of stock SpringBoard. The shell owns input, display power and the power button, and includes a supervisor that restores stock SpringBoard if the shell does not become healthy or stops heartbeating. Stock SpringBoard and its launchd job are kept as the recovery path, and the package also installs a small **ClassicTouch Return** app for switching back from stock.

### What is the same, what changes

Both packages provide the same ClassicTouch UI and music features. The difference is how much of iOS ClassicTouch owns:

| | ClassicTouch (App + Overlay) | ClassicTouch Shell |
|---|---|---|
| Runs as | App + MobileSubstrate dylib inside stock SpringBoard | Replacement for the SpringBoard launchd job |
| Stock SpringBoard | Stays active; overlay can be switched off | Not loaded; kept on disk as recovery |
| MobileSubstrate | Required | Not used |
| System buttons and power | Handled by stock iOS | Handled by ClassicTouch Shell (blank/wake, power menu) |
| Brightness and standby | Stock iOS settings | ClassicTouch Settings |
| Activation | Respring after install | Installs disabled; enable over SSH |
| Recovery | Turn the overlay off | Supervisor fail-safe, Exit to Stock iOS, SSH commands |
| Tested target | iPod touch 1G on iPhone OS 3.1.3 | iPod touch 1G on iPhone OS 3.1.3 only |

Do not run the overlay and ClassicTouch Shell at the same time. The installers detect the other package and keep the overlay disabled automatically.

## Supported devices

### ClassicTouch (App + Overlay `.deb`)
- **Tested on real hardware:** `iPod touch 1G` (`iPod1,1`) on **iPhone OS 3.1.3** (jailbroken, MobileSubstrate installed).
- **Experimental (built for, not yet tested on hardware):** Jailbroken 32-bit rootful iPods on **`iOS 3.1 – 6.1.6`** (`armv6` / `armv7`, `iPod touch 2G – 5G`) with MobileSubstrate.
- **Not supported:** Non-jailbroken devices, `iOS 1.x – 3.0`, `iOS 7+`, `arm64`, or rootless jailbreaks.

### ClassicTouch Shell (`.deb`)
- **Tested on real hardware:** **`iPod touch 1G` (`iPod1,1`) on `iPhone OS 3.1.3` only.**
- **Experimental (legacy path, untested):** iPod touch 2G / 3G / 4G on their iOS 3.x–5.x releases. These use the same SpringBoard-owned HID/display model, but only 3.1.3 has been validated.
- **Not ready:** iPod touch 4G on iOS 6.1.6 and iPod touch 5G on iOS 6.x. iOS 6 uses `backboardd`; `IPCShellHost6` is still a stub.
- **Not supported:** iPhone/iPad, non-jailbroken devices, `iOS 1.x – 3.0`, `iOS 7+`, `arm64`, or rootless jailbreaks.

The app package is built for any jailbroken 32-bit rootful iPod on iOS 3.1–6.1.6 with MobileSubstrate, but only 1G 3.1.3 is tested. The shell package is much narrower: it only activates on 1G 3.1.3 until another backend is ported. See the **[full device matrix and status definitions](docs/DEVICE-SUPPORT.md)**.

**4-inch displays:** the only 4-inch iPod is the touch 5G (320×568 pt, iOS 6). The app/overlay installs there but is experimental and letterboxes the 320×288 Classic canvas instead of using the full height; the shell has no iOS 6 backend yet.

## Installation

Download the `.deb` you want from the **[Releases](https://github.com/n4vxn/classictouch/releases)** page, or build it from source. Each package has a full guide with requirements, recovery and troubleshooting:

- **[ClassicTouch (App + Overlay) installation guide](docs/INSTALL-APP.md)**
- **[ClassicTouch Shell installation guide](docs/INSTALL-SHELL.md)**

### ClassicTouch (App + Overlay)
Install `com.n4vxn.classictouch_<version>_iphoneos-arm.deb` with **iFile** or SSH, then respring. Requires MobileSubstrate. See the [full guide](docs/INSTALL-APP.md).

### ClassicTouch Shell (Replaces SpringBoard)
Install `com.n4vxn.classictouch.shell_<version>_iphoneos-arm.deb` with **iFile** or SSH. It installs disabled so stock SpringBoard keeps running; activate it once over SSH:

```sh
/usr/libexec/classictouch-shell-enable
```

Use **Settings → Exit to Stock iOS** to go back to stock, and **ClassicTouch Return** (or **Settings → Return to Shell** in the full app) to come back. See the [full guide](docs/INSTALL-SHELL.md).

### Upgrading

Install the new `.deb` over the old one. Both packages keep existing settings, and ClassicTouch Shell preserves its current mode: an active shell restarts into the new build automatically, while a device deliberately left on stock stays on stock (with its stock apps intact). No manual re-enable is needed for a normal upgrade.

### Shell commands

```sh
/usr/libexec/classictouch-shell-enable        # activate ClassicTouch Shell (--force to test other targets)
/usr/libexec/classictouch-shell-disable       # return to stock SpringBoard (apps stay lean)
/usr/libexec/classictouch-shell-switch stock  # return to stock SpringBoard + restore stock apps
/usr/libexec/classictouch-shell-switch shell  # switch back to ClassicTouch Shell
/usr/libexec/classictouch-shell-switch status # show the current mode
```

`classictouch-shell-disable` only disables the shell; it leaves the lean app set in place. Use `classictouch-shell-switch stock` to restore all stock apps. If a restored icon is missing from the home screen, run `uicache` and let SpringBoard respring.

## Build from source

Requires macOS with the **iPhone OS 3.1.3 SDK** at `work/sdk/iPhoneOS3.1.3.sdk` (or `IPC_SDK`), `clang`, and `ldid`:

```sh
make app                # compile fat armv6 + armv7 app and overlay dylib
make assets             # render theme PNGs from assets/svg (rsvg-convert or sips)
make deb                # build ClassicTouch .deb
make deb-shell          # build ClassicTouch Shell .deb
make release-check      # build both, verify both carry the same code, print hashes
./scripts/verify_v1.sh  # check archs, frameworks, signatures, and bundle layout
```

Restrict architectures with `IPC_ARCHS`, e.g. `IPC_ARCHS=armv6 make app`.

## Debug logging

App logging is off by default. To write logs to `/tmp/classictouch.log` (256 KiB cap), run:

```sh
touch /var/mobile/Library/ClassicTouch/debug
```

and relaunch the UI. Remove the file to turn logging off. The shell supervisor writes `/var/mobile/Library/ClassicTouch/supervisor.log`.

## Contributing

Both packages share the same UI/media/input code, and the shell package copies
the app built by the app package. Changes must be built and tested in **both**
modes before release; see [CONTRIBUTING.md](CONTRIBUTING.md).

## Documentation

- [Architecture & module map](docs/ARCHITECTURE.md)
- [ClassicTouch Shell reverse engineering notes](docs/classictouch-shell-RE.md)
- [ClassicTouch (App + Overlay) installation](docs/INSTALL-APP.md)
- [ClassicTouch Shell installation](docs/INSTALL-SHELL.md)
- [Device support matrix](docs/DEVICE-SUPPORT.md)
- [Porting and testing support for other devices](docs/PORTING.md)
- [Release checklist](docs/RELEASE.md)
