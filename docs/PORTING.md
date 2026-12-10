# Porting and testing support

This guide is for testing ClassicTouch Shell on a new device/iOS version and
for adding the backend needed to support it. The app/overlay package is much
safer to try first; the shell replaces SpringBoard and needs a recovery drill.

Read [Device support](DEVICE-SUPPORT.md) first for the current status matrix.

## Do not test on your main device

The shell is the system UI. A bad build can leave the device without a usable
display or with a crash loop. Before enabling it on a new target:

- Use a spare, jailbroken device you can restore.
- Make sure **OpenSSH** works and you can log in as `root`.
- Make sure you know how to restore that exact model and iOS version.
- Keep `/Library/ClassicTouch/SpringBoard.plist.stock` and
  `/Library/ClassicTouchBackup/` intact.
- Test the recovery path once before enabling the shell:
  ```sh
  /usr/libexec/classictouch-shell-disable
  /usr/libexec/classictouch-shell-enable
  ```
  Confirm stock SpringBoard comes back and the shell comes back.

## How the shell is layered

```
IPCAppDelegate
  └── IPCShellRuntime
        ├── IPCShellHostFactory  -> IPCShellHost3 (iOS 3/4/5, legacy)
        │                           IPCShellHost6 (iOS 6+, backboardd; stub)
        ├── IPCEventHost          -> HID / button / touch source
        ├── IPCPowerDisplayDriver -> backlight, blank, wake, idle
        └── IPCClassicRootViewController -> the Classic UI
```

`IPCShellHostFactory` picks the backend. `IPCShellHost` exposes an event host
and a power/display driver; the UI never talks to IOKit or GraphicsServices
directly. The display power state is owned by the backend, and the supervisor
only cares that the app reports healthy and keeps heartbeating.

The legacy backend (`IPCShellHost3`) is the only implemented one. The iOS 6
backend (`IPCShellHost6`) intentionally returns `NO`; the launcher then hands
control back to stock SpringBoard.

## Test an existing build on another device

### 1. Record the target

```sh
sysctl -n hw.machine
sysctl -n hw.model
grep -A1 '<key>ProductVersion</key>' /System/Library/CoreServices/SystemVersion.plist
```

Write down the model identifier, iOS version and architecture. Do not rely on
the marketing name alone.

### 2. Install the safer package first

Install the **ClassicTouch (App + Overlay)** `.deb` and respring. This validates
the UI, music library, audio, cover flow and the fixed 320×480 layout without
touching the boot path. Note anything that already fails before testing the
shell.

### 3. Install the shell package

On iOS 3.x other devices the package installs normally but activation is gated:

```sh
dpkg -i /tmp/com.n4vxn.classictouch.shell_<version>_iphoneos-arm.deb
```

On iOS 4+ the package dependency is currently limited to `firmware (<< 4.0)`,
so testing needs:

```sh
dpkg -i --force-depends /tmp/com.n4vxn.classictouch.shell_<version>_iphoneos-arm.deb
```

The package installs disabled and strips the lean app set. Verify:

```sh
ls -l /Library/ClassicTouch/SpringBoard.plist.stock
ls -l /Library/ClassicTouch/SpringBoard-shell.plist
launchctl list | grep classictouch
/usr/libexec/classictouch-shell-switch status
```

### 4. Activate only with the force flag

The activation script blocks targets outside the tested set:

```sh
/usr/libexec/classictouch-shell-enable --force
```

On an iOS 6 target the stub should return `NO` and stock SpringBoard should
come back. If the screen stays black, wait for the supervisor (75 second boot
window) and then follow the recovery steps below.

### 5. Collect evidence

```sh
/usr/libexec/classictouch-shell-switch status
cat /var/mobile/Library/ClassicTouch/shell-healthy
cat /var/mobile/Library/ClassicTouch/shell-heartbeat
cat /var/mobile/Library/ClassicTouch/supervisor.log
cat /tmp/classictouch-shell.log
```

Enable app logging before the run:

```sh
touch /var/mobile/Library/ClassicTouch/debug
```

and read `/tmp/classictouch.log` after relaunching.

## Test checklist

Record pass/fail for each item:

- Boot reaches the shell within 75 seconds; `shell-healthy` and `shell-heartbeat`
  update; supervisor log has no fail-safe.
- Click wheel rotates, accelerates and does not skip in the wrong direction.
- SELECT opens rows; MENU goes back; long MENU returns to the root screen.
- Home button behaves as MENU; long Home returns home.
- Power short-press blanks the panel completely (check in a dark room) and
  wakes it; power hold opens the power menu.
- Idle standby dims, then blanks; any input wakes the UI.
- Brightness slider changes the actual backlight and persists.
- Songs, Artists, Albums, Playlists load; album art appears.
- Play/pause, next/previous, Now Playing and Cover Flow work.
- Volume buttons work on models that have them.
- Settings rows work, including Restart Shell.
- Settings → Exit to Stock iOS restores SpringBoard and the stock app set.
- ClassicTouch Return and Settings → Return to Shell come back.
- Reboot and Power Off work.
- `dpkg -r com.n4vxn.classictouch.shell` restores stock SpringBoard and apps.

## Recovery

From a working SSH session:

```sh
/usr/libexec/classictouch-shell-disable       # stock UI; apps stay lean
/usr/libexec/classictouch-shell-switch stock  # stock UI + stock apps
```

If the shell is crash-looping:

```sh
cat /var/mobile/Library/ClassicTouch/disable
rm -f /var/mobile/Library/ClassicTouch/disable
cat /var/mobile/Library/ClassicTouch/supervisor.log
```

The supervisor writes `disable`, restores the stock app set and the stock job,
then reloads it. A fail-safe should land on a normal stock home screen; if the
app restore failed, run `classictouch-shell-switch stock` manually.

If SSH is not reachable, use the restore method for that device/iOS. The 1G has
no signed IPSW path anymore, so do not test a 1G without knowing its specific
restore/jailbreak procedure.

## Adding support

### Step 1: choose the backend

| Target | Backend | Why |
|---|---|---|
| iOS 3.x, 4.x, 5.x | `IPCShellHost3` (legacy) | SpringBoard owns HID, render server, display and backlight |
| iOS 6.x | `IPCShellHost6` | `backboardd` owns HID/display/backlight and app lifecycle |

Do not force the legacy backend onto iOS 6. `IPCShellHostFactory` probes for
`/usr/libexec/backboardd` and `BackBoardServices.framework`; keep that probe
accurate if you change the detection logic.

### Step 2: build the right architecture

The build defaults to a fat `armv6` + `armv7` app. For an `armv7`-only target:

```sh
IPC_ARCHS=armv7 make app
make deb-shell
```

Keep `ldid` signatures and the shell entitlements consistent with the stock
SpringBoard of that OS (see `shell/payload/ClassicTouchShell.entitlements`).

### Step 3: legacy backend (iOS 3/4/5)

Start from `IPCShellHost3` and re-verify each private call on the target OS.
SpringBoard internals are not stable across iOS 3, 4 and 5.

Reverse engineer the target SpringBoard and record:

- How it creates/opens `IOHIDEventSystem` and which process owns
  `com.apple.iohideventsystem`.
- Keyboard/consumer-page button usages and `down` field offsets, or the
  GSEvent equivalents.
- Digitizer fields and touch-to-GSEvent translation.
- `CAWindowServerDisplay` blanking method and the main display object.
- Backlight/PMU path (`DisplayBrightness`, `DisplayBrightnessFactor`,
  `DisplayBrightnessFadePeriod`, `DisplayBrightnessFactorWithFade`, or the
  per-OS replacement).
- Idle timer, lock/power behavior and audio session handoff.

The current 3.1.3 evidence is in
[ClassicTouch Shell reverse engineering notes](classictouch-shell-RE.md). Add a
separate section per OS once you verify it; do not silently reuse 3.1.3 facts.

`IPCShellHost3` uses runtime selectors and IOKit properties rather than
hardcoded addresses, but the class names, selectors, HID constants and display
objects can still change. Treat every call as unverified until it runs on the
target.

### Step 4: iOS 6 backend (`backboardd`)

Implement `IPCShellHost6` (see the header comments). On iOS 6:

- `backboardd` is the HID/event sink and handles auto-dim/backlight and app
  lifecycle; SpringBoard talks to it through `BackBoardServices`.
- The shell must **not** advertise `com.apple.iohideventsystem` or
  `com.apple.CARenderServer`. Those names belong to the system.
- The SpringBoard job and Mach services list must be reduced to only what the
  shell actually implements.
- Touches/buttons arrive through the system event path; verify how the shell's
  window context becomes the foreground/system UI before assuming UIKit will
  receive them.
- Backlight control is available through `BackBoardServices`
  (`BKSHIDServicesSetBacklightFactorWithFadeDuration(float factor, int
  duration)` is one documented entry point). Find the display-state/blank API
  for the target version and verify it in a dark room.
- App launch/suspend/terminate is owned by `backboardd`. The shell is a UI
  client, not the owner of the app lifecycle. Decide what SpringBoard services
  the shell still needs to provide and what it can ignore.

Useful APIs/frameworks to investigate for a specific version:
`BackBoardServices`, `SpringBoardServices`, `BKSWorkspace`,
`BKSApplicationStateMonitor`, `BKSSystemService`, and the stock SpringBoard
classes for the same firmware. Confirm everything by disassembly/runtime on the
target; the Apple Wiki summaries are orientation, not an ABI contract.

Validate on the **iPod touch 4G on 6.1.6** first: it is the last iOS 6 device and
the most likely to have complete symbol/class information. Then test the iPod
touch 5G on 6.1.3.

### Step 5: update the gates

Once a target passes the checklist:

- Update `classictouch-shell-enable` to allow that model/iOS combination (and
  keep refusing everything else).
- Update the package `Depends:` if the supported iOS range changes.
- Update `IPCShellHostFactory` if the detection logic needs a new probe.
- Update [Device support](DEVICE-SUPPORT.md) and the README.
- Add the evidence to [ClassicTouch Shell reverse engineering
  notes](classictouch-shell-RE.md).

Never mark a target tested without a full boot/blank/wake/exit/recovery pass.

## RE and on-device tooling

Host-side:

```sh
nm -u SpringBoard
otool -oV SpringBoard
ldid -e SpringBoard
# class-dump / your preferred ObjC dumper
```

On-device probes in this repository:

- `tools/ioprobe` — enumerate display/backlight/power services and properties.
- `tools/iobl` — read the PMU backlight level.
- `tools/iodisplay` — exercise the raw framebuffer power call.
- `work/re/` — the existing SpringBoard 3.1.3 dump and notes.

Logs:

- `/tmp/classictouch.log` — app/UI log (enable with
  `/var/mobile/Library/ClassicTouch/debug`).
- `/tmp/classictouch-shell.log` — shell launcher/job output.
- `/var/mobile/Library/ClassicTouch/supervisor.log` — health, fail-safe and
  switch requests.

## Definition of done

A new target is “tested” only when:

- It boots to the shell without a fail-safe.
- Display blank/wake is actually dark (check in a dark room).
- Buttons, wheel/touch, audio, library and settings pass the checklist.
- Exit to Stock iOS restores SpringBoard **and** the stock app set.
- Return to Shell works from the Return app.
- Uninstall restores stock SpringBoard and apps.
- The recovery path has been exercised at least once.
- Logs and evidence are recorded and the support matrix/gates are updated.

## Reporting a result

Include:

- Device identifier, iOS version, architecture, jailbreak tool.
- Whether the app/overlay package worked first.
- Shell install method (`dpkg` flags) and activation flags.
- Pass/fail for each checklist item.
- `classictouch-shell-switch status`, supervisor log, app log.
- Exact point of failure and the last screen shown.
