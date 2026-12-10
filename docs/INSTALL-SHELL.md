# ClassicTouch Shell — Installation guide

ClassicTouch Shell replaces the `com.apple.SpringBoard` launchd job so the
device boots straight into ClassicTouch instead of stock SpringBoard. It owns
the UI, input, display power and the power button, and includes a root
supervisor that returns to stock SpringBoard if the shell fails to start or
stops responding.

If you only want the ClassicTouch UI over stock iOS, use
[ClassicTouch (App + Overlay)](INSTALL-APP.md) instead. Do not enable both at
once.

## Supported target

- **Tested:** iPod touch 1G (`iPod1,1`) on **iPhone OS 3.1.3**.
- **Experimental, untested:** iPod touch 2G / 3G / 4G on iOS 3–5. They use the
  legacy SpringBoard-owned path, but only 3.1.3 has been validated.
- **Not ready:** iOS 6 targets (iPod touch 4G on 6.1.6, iPod touch 5G on 6.x).
  `backboardd` owns HID/display there and `IPCShellHost6` is still a stub.
- The activation script refuses other hardware/iOS versions unless `--force`
  is passed for testing. See the
  [device support matrix](DEVICE-SUPPORT.md) and
  [porting guide](PORTING.md) before testing.
- **Not supported:** non-jailbroken devices, iOS 1.x–3.0, iOS 7+, `arm64` or
  rootless jailbreaks.

## What the package changes

| Path | Purpose |
|---|---|
| `/Library/ClassicTouch/SpringBoard-shell.plist` | Replacement SpringBoard launchd job |
| `/Library/ClassicTouch/SpringBoard.plist.stock` | Backup of the real stock job |
| `/Library/LaunchDaemons/com.n4vxn.classictouch-shell-supervisor.plist` | Root supervisor job |
| `/usr/libexec/classictouch-shell` | Launcher that chooses shell or stock |
| `/usr/libexec/classictouch-shell-enable` | Activate the shell |
| `/usr/libexec/classictouch-shell-disable` | Return to stock SpringBoard |
| `/usr/libexec/classictouch-shell-switch` | Switch modes and restore/strip apps |
| `/Applications/ClassicTouchShell.app` | The shell UI |
| `/Applications/ClassicTouchReturn.app` | One-button **Return to Shell** app shown on stock |
| `/Library/ClassicTouchBackup/` | Stock apps/locales moved aside for the lean shell |
| `/var/mobile/Library/ClassicTouch/` | Health, heartbeat, flags and supervisor log |

Installing the package is deliberately not the same as enabling it:

- It copies the shell job and saves the stock job.
- It moves a set of stock apps and unused locales into
  `/Library/ClassicTouchBackup` to leave a lean app set.
- It writes `/Library/ClassicTouch/shell.hold`, so the launcher keeps running
  **stock SpringBoard** until you explicitly enable the shell.

Nothing in `/var/mobile` user data (music, photos, messages, settings) is moved.

## Requirements

- Jailbroken iPod touch 1G on iPhone OS 3.1.3.
- **OpenSSH is required for the first activation.** The package installs
  disabled; you enable it with a root SSH command. (iFile can install the
  `.deb`, but it cannot run the activation command.)
- Root password for SSH (default `alpine`).
- Do not install while the ClassicTouch overlay is enabled; the packages
  disable the overlay automatically, but only the shell should own SpringBoard.

## Before you install

1. Confirm SSH works and you can log in as `root`.
2. Keep the device charged. Installation and activation restart SpringBoard.
3. Do not delete these after installing:
   - `/Library/ClassicTouch/SpringBoard.plist.stock`
   - `/Library/ClassicTouchBackup/`
4. If you use the overlay package as well, expect it to be disabled while the
   shell package is installed.

## Install the package

### With iFile

1. Copy `com.n4vxn.classictouch.shell_<version>_iphoneos-arm.deb` to the device.
2. Open it in **iFile → Installer** and install.
3. Stock SpringBoard remains the active UI (the shell is on hold).

### Over SSH

```sh
scp com.n4vxn.classictouch.shell_<version>_iphoneos-arm.deb root@<device-ip>:/tmp/
ssh root@<device-ip> \
  "dpkg -i /tmp/com.n4vxn.classictouch.shell_<version>_iphoneos-arm.deb"
```

If you built from source, the file is at
`build/com.n4vxn.classictouch.shell_<version>_iphoneos-arm.deb`.

The install may restart SpringBoard once. That is expected; you should still
land on stock SpringBoard because the hold flag is present.

## Activate the shell

```sh
ssh root@<device-ip> /usr/libexec/classictouch-shell-enable
```

The script:

- clears the hold/disable flags,
- puts the shell job in place (keeping the stock backup),
- restarts SpringBoard,
- lets the supervisor wait up to 75 seconds for the shell to report healthy.

If the shell does not become healthy, the supervisor writes
`/var/mobile/Library/ClassicTouch/disable`, restores the stock SpringBoard job
and relaunches stock.

Check the mode and health:

```sh
/usr/libexec/classictouch-shell-switch status
cat /var/mobile/Library/ClassicTouch/shell-healthy
cat /var/mobile/Library/ClassicTouch/shell-heartbeat
```

`shell-healthy` is written about 10 seconds after the UI is up;
`shell-heartbeat` is refreshed every 5 seconds. Health timestamps older than the
current boot are ignored, so a stale marker cannot mask a failed start.

The supervisor log is `/var/mobile/Library/ClassicTouch/supervisor.log`.

## Daily use

- **Home** acts as `MENU`; hold it to return to the root menu.
- **Power** short-press blanks/wakes the panel; hold for 2.5 seconds for the
  power menu (Power Off / Reboot).
- **Settings → Brightness** adjusts the backlight with the click wheel.
- **Settings → Standby** sets the auto-dim/off timeout.
- **Settings → Restart Shell** cleanly relaunches ClassicTouch.
- **Settings → Exit to Stock iOS** restores stock SpringBoard and the stock app
  set (see below).
- Volume is handled on models that have volume buttons.

## Switch back to stock iOS

From the shell UI, open **Settings → Exit to Stock iOS**. The request goes to
the supervisor, which restores the stock app set, writes the disable flag,
restores the stock SpringBoard job and relaunches it.

Over SSH, use the mode switcher when you also want the stock apps back:

```sh
/usr/libexec/classictouch-shell-switch stock   # stock SpringBoard + stock apps
/usr/libexec/classictouch-shell-switch status  # show the current mode
```

`/usr/libexec/classictouch-shell-disable` also returns to stock SpringBoard, but
it does **not** restore the stripped apps. Use `classictouch-shell-switch stock`
if you want the normal app set back.

## Return to ClassicTouch Shell

From stock, open **ClassicTouch Return** and tap **Return to Shell**. If the
full ClassicTouch app is installed, you can also open it and use
**Settings → Return to Shell**. Both write a request that the supervisor turns
into a re-strip and activation.

Over SSH:

```sh
/usr/libexec/classictouch-shell-switch shell  # re-strip apps + activate shell
/usr/libexec/classictouch-shell-enable        # activate without re-stripping
```

## Recovery

The shell is designed to fail back to stock:

- The shell reports healthy within 75 seconds of the job starting.
- If it never reports, or its heartbeat goes stale (60 seconds), the supervisor
  writes the disable flag, restores the stock SpringBoard job and relaunches
  stock.
- A crash loop is capped; after too many unexpected exits it also fails back.
- `classictouch-shell-disable` is always safe to run, even when the shell is not
  running.

If the device still lands on a black or unusable screen:

1. SSH in (OpenSSH is not removed by the shell).
2. Run:
   ```sh
   /usr/libexec/classictouch-shell-disable
   ```
   or, to restore apps as well:
   ```sh
   /usr/libexec/classictouch-shell-switch stock
   ```
3. If the shell refuses to start, check for and remove the disable flag:
   ```sh
   cat /var/mobile/Library/ClassicTouch/disable
   rm -f /var/mobile/Library/ClassicTouch/disable
   ```
4. Read `/var/mobile/Library/ClassicTouch/supervisor.log` and
   `/tmp/classictouch.log` (enable app logging first).

A fail-safe restores stock SpringBoard **and** the stock app set, so the device
lands on a normal stock iOS home screen rather than an app-less SpringBoard. If
the app restore itself fails, run `classictouch-shell-switch stock` to move the
apps back from `/Library/ClassicTouchBackup`.

## Update

Install the new `.deb` over the old one:

```sh
dpkg -i /tmp/com.n4vxn.classictouch.shell_<version>_iphoneos-arm.deb
```

Upgrades are mode-preserving: if the shell was active it restarts into the new
build automatically, and if the device was deliberately on stock it stays on
stock with the stock app set restored. The package detects the upgrade from
the version dpkg passes to `postinst`; it only writes the hold flag on a first
install. No manual `classictouch-shell-enable` is required after a normal
update, and an active shell is not dropped to the stock launcher.

Upgrade is also settings-safe: `com.n4vxn.classictouch.plist` is created from a
template only when missing, so wheel/brightness/standby preferences persist.

## Uninstall

```sh
dpkg -r com.n4vxn.classictouch.shell
```

The `prerm` script restores the stock SpringBoard job and the stock app set,
stops the supervisor and reloads stock SpringBoard. You do not need to switch
back manually first.

## Troubleshooting

| Problem | What to do |
|---|---|
| Device boots to stock after an update | Should not happen; check `dpkg -s com.n4vxn.classictouch.shell` and `supervisor.log`. Run `classictouch-shell-enable` manually to recover. |
| Shell never appears, stock returns | The supervisor failed safe. Check `supervisor.log`, fix the cause, remove `disable` and run `classictouch-shell-enable`. |
| Shell is stuck on a black screen | SSH in and run `classictouch-shell-disable`; the supervisor will also fall back on its own. |
| `classictouch-shell-enable` refuses | The device/firmware is outside the tested target. Use `--force` only for testing; the iOS 4–6 backend is not finished. |
| Return app does not switch | Confirm the supervisor is installed and running (`launchctl list` should show `com.n4vxn.classictouch-shell-supervisor`), and check `supervisor.log`. |
| Stock apps missing after a fail-safe | The supervisor restores them automatically; if that failed, run `classictouch-shell-switch stock` to move them back from `/Library/ClassicTouchBackup`. |
| Need verbose UI logs | `touch /var/mobile/Library/ClassicTouch/debug`, relaunch, then read `/tmp/classictouch.log`. |

## Safety notes

- Keep `/Library/ClassicTouch/SpringBoard.plist.stock` and
  `/Library/ClassicTouchBackup/` intact. They are the recovery path.
- Do not enable the ClassicTouch overlay while the shell is installed.
- Do not delete the supervisor job; it is what returns you to stock if the
  shell fails.
- The shell never removes user data; the only files it moves are stock app
  bundles, locales, and its own control markers.
