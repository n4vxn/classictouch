# ClassicTouch Shell — reverse-engineering notes (iOS 3.1.3)

Target: `/System/Library/CoreServices/SpringBoard.app/SpringBoard`
SHA-256 `b2ca875c968da1917ffe577b708c730c8e59ddfaa3c94efd5510fa57b2d1539d`

These notes are the evidence base for `src/ClassicTouch/Platform/IPCShellHost3.m`.
Nothing here is guessed; addresses are stock VAs and were read from the binary.

## Ownership model on 3.1.3

SpringBoard is not just an app. It owns:

| Concern | Stock implementation |
|---|---|
| HID server (`com.apple.iohideventsystem`) | `sub_4277C`: `IOHIDEventSystemCreate(kCFAllocatorDefault)` + `IOHIDEventSystemOpen(sys, sub_42380, 0, 0, 0)` |
| Touch → GSEvent translation | `sub_42380` (HID callback) → `sub_411CC` (build `__GSEvent`) → `sub_407DC` (`GSSendEvent` / `GSSendSystemEvent`) |
| System event port | `PurpleSystemEventPort` via `GSGetPurpleSystemEventPort()` |
| Render server (`com.apple.CARenderServer`) | QuartzCore starts it in-process; SpringBoard has no `CARenderServer*` import |
| Backlight / dim / sleep | `-[SpringBoard setBacklightLevel:]`, `turnOffBacklight`, `dimToBlack`, `undim`, `IORegisterForSystemPower` |
| Buttons | HID callback + `menuButtonUp:`, `lockButtonUp:`, `-[VolumeControl handleVolumeEvent:]` |
| SpringBoardServices ABI | `com.apple.springboard.services` MIG msgids `0x1E8480–0x1E84EE` |

Consequence: a replacement that does not open the HID system has no touch input.
A replacement that advertises a Mach name but never replies makes clients block
forever, which is worse than not advertising the name.

## Mach services

Stock SpringBoard acquires names with `GSRegisterPurpleNamedPort(name)` (not
`bootstrap_check_in`). launchd owns the names through the job plist.

| Name | Required for | Wire format |
|---|---|---|
| `PurpleSystemEventPort` | GSEvent routing | libGraphicsServices |
| `com.apple.iohideventsystem` | touch + buttons | IOKit HID MIG |
| `com.apple.CARenderServer` | rendering | QuartzCore |
| `com.apple.springboard.services` | SpringBoardServices clients | MIG `0x1E8480–0x1E84EE` |
| `com.apple.springboard.UIKit.migserver` | UIKit | `<bundle-id>.UIKit.migserver` |
| `com.apple.springboard.watchdogserver` | watchdog assertions | reply one byte `0x01` |
| `com.apple.SBUserNotification` | install/profile prompts | raw Mach, XML plist at msg+0x1C |
| `com.apple.springboard` | per-app event port | bundle-id port |
| `com.apple.springboard.remotenotifications` | APNS (inert on iPod) | MIG |
| `com.apple.smsserver` | SMS (inert on iPod) | MIG |

The replacement app's `CFBundleIdentifier` must be `com.apple.springboard` so
UIKit checks in `com.apple.springboard.UIKit.migserver`.

## Exact HID call shapes (from disassembly)

```c
IOHIDEventSystemRef sys = IOHIDEventSystemCreate(kCFAllocatorDefault);
IOHIDEventSystemOpen(sys, hidCallback, 0, 0, 0);   // event is 4th callback arg
```

`hidCallback` (stock `sub_42380`):

```c
switch (IOHIDEventGetType(event)) {
case kIOHIDEventTypeDigitizer: sub_411CC(event); break;
case ...: sub_41DAC(event); break;
...
}
```

Touch fields used by `sub_411CC`:

```c
IOHIDEventGetIntegerValue(event, 0xB0007);      // hand info
IOHIDEventGetChildren(event);                   // CFArray of fingers
IOHIDEventGetIntegerValue(finger, 0xB0006);     // child type / path id
IOHIDEventGetIntegerValue(finger, 0xB0005);     // range
IOHIDEventGetFloatValue(finger, 0xB0000);       // x
IOHIDEventGetFloatValue(finger, 0xB0001);       // y
```

GSEvent send (`sub_407DC`):

```c
if (sendEventHook && sendEventHook(event, port, flag) == 0) return;
if (flag == 0) GSSendEvent(event, port);
else           GSSendSystemEvent(event);
```

## Backlight / power

`-[SpringBoard setBacklightLevel:]`, `turnOffBacklight`,
`turnOffBacklightAfterDelay`, `dimToBlack`, `undim`, plus
`IORegisterForSystemPower` / `IOAllowPowerChange` and
`IOPMAssertionCreateWithName` / `IOPMAssertionRelease`.

Backlight is **not** a GraphicsServices call in stock SpringBoard. It is an
IOHIDEventSystem property, and the property depends on the operation:

| Method | HID property | Notes |
|---|---|---|
| `setBacklightLevel:` (`sub_3FA2C`) | `DisplayBrightness` | Absolute user level; the value the Settings slider changes. |
| `setBacklightFactor:` -> fade engine (`sub_3FC68`) | `DisplayBrightnessFadePeriod`, then `DisplayBrightnessFactorWithFade` | Fades the multiplier used for dim/undim/screen off. |
| no-fade branch (`sub_3FC68`) | `DisplayBrightnessFactor` | Immediate factor when the fade period is not positive. |
| `setBacklightFactorPending:` (`sub_3FAAC`) | `DisplayBrightnessFactorPending` | Arms the next factor. |

`turnOffBacklight` (`sub_3E48`) is `[self setBacklightFactor:0.0]`, i.e. the fade
engine, not `DisplayBrightness = 0`. Setting `DisplayBrightness` to 0 is clamped
by the panel driver on the 1G (the property reads back 0 but the backlight stays
lit). Screen off must therefore drive `DisplayBrightnessFactorWithFade` to 0 and
leave `DisplayBrightness` at the user level so wake restores it.

`lockDevice:` (`sub_3C28`) routes through `sharedAwayController` and
`frontLocked:animate:automatically:`; the away controller owns the lock-screen
transition.

`-[VolumeControl handleVolumeEvent:]` switches on `GSEventGetType()` and
distinguishes increase/decrease with a 5 ms `cancelPreviousPerformRequests`
pair. The 1G has no volume buttons, so this path is inert there.

## Display blank / panel power

`-[SpringBoard _setScreenBlanked:]` (`sub_3FB88`) branches on the simulator flag:

- Device: `[gMainDisplay setBlanked:blank]` (the selector is
  `CAWindowServerDisplay setBlanked:`; the global is filled in at startup from
  the window server's display list).
- Simulator: `showSimulatedScreenBlank` / `hideSimulatedScreenBlank`.

`-[CAWindowServerDisplay setBlanked:]` (QuartzCore `0x97610`) calls
`CA::WindowServer::Server::set_blanked(bool)` (`0x87320`), which swaps a black
render context. `CA::WindowServer::IOMFBDisplay::set_enabled(bool)` (`0x822a0`)
opens the main framebuffer and calls `IOMobileFramebufferRequestPowerChange`:

| Argument | Meaning |
|---|---|
| `0` | display off |
| `1` | display on |

Backlight alone is insufficient on the 1G: the HID properties reach the PMU
(`ApplePCF50635PMUBacklight`, `IODisplayParameters.brightness.value` 0-127) and
read back correctly, but the panel still emits light until the window server
blank/power path runs. `setBlanked:` is the stock blank operation; the shell
uses it for both power-button standby and idle blanking.

Do **not** call `IOMobileFramebufferRequestPowerChange` from the shell wake
path. On a screen that has gone through the system display-sleep state it can
block uninterruptibly inside the display driver; the shell then stops
heartbeating, cannot be killed normally, and only a reboot recovers it. The
window-server `setBlanked:` path is sufficient for both blank and wake once the
shell holds the same power assertion stock SpringBoard uses.

SpringBoard holds a `NoIdleSleepAssertion` (strings `NoIdleSleepAssertion`,
`prevent sleep timer fired, taking power assertion`, `_holdPowerAssertion:`).
The shell creates one with `IOPMAssertionCreateWithName` and keeps it while the
UI is awake or audio is active. Once the panel is blank, the audio session is
inactive and the device is unplugged, the assertion is released so iOS can
enter idle sleep; `IPCStandbyDidBlankNotification` drives that decision and
`UIDeviceBatteryStateDidChangeNotification` re-evaluates it on charger changes.
`setIdleTimerDisabled:` follows the same state, and UIKit's `lockDevice:` is
ignored while the panel is already blank so auto-lock cannot self-wake.

Before releasing the assertion the app writes `sleeping` in the state
directory. The supervisor treats a short stale-heartbeat interval after that
marker as a legitimate suspend, but still fails safe if the shell does not
heartbeat within the wake grace. This keeps fail-safe coverage while allowing
the largest idle power saving. Sleep/wake and the WDT risk must be re-tested
on hardware for any change to this policy.

## Media library on the 3.x shell

There is no MediaLibrary server when SpringBoard is replaced. Never call
`MPMediaQuery`/`MPMediaLibrary` on the shell: the query blocks for its timeout
looking for a daemon that is not running (device log:
`MPMediaLibrary: Unable to launch iPod library server: SpringBoard is not
running`, followed by `Message collectionsForQuery: timed out`). In particular
the playlist query must be gated on `assetURLSupported` (iOS 4+) and skipped on
3.x. Repeated MediaPlayer timeouts around USB/charger changes ended in a
watchdog reset (`Paniclog ... WDT timeout` with `ClassicTouch` as the hung
task). The shell uses the file/ID3 library only.

## Buttons

UIKit's `-[UIApplication handleEvent:withNewEvent:]` dispatches GSEvents to
`_UIApp` selectors. The relevant GSEvent types:

| Type | Selector |
|---|---|
| 1000 / 0x3E8 | `menuButtonDown:` |
| 1004 / 0x3EC | `menuButtonUp:` |
| 1010 / 0x3F2 | `lockButtonDown:` |
| 1011 / 0x3F3 | `lockButtonUp:` |
| 1006–1009 / 0x3EE–0x3F1 | `volumeChanged:` |
| 1014 / 0x3F6 | `lockDevice:` |
| 100 / 0x64 | `resetIdleTimer` |
| 1102 / 0x44E | `setBacklightFactor:` |
| 1103 / 0x44F | `setBacklightLevel:` |

HID keyboard events (type 3) use Consumer page `0x0C`:

| Usage | Button |
|---|---|
| `0x30` | lock / power |
| `0x40` | menu / home |
| `0xE9` | volume up |
| `0xEA` | volume down |
| `0x21` | headset |
| `0x2E` | ringer |

Fields: `0x30000` usage page (`0x0C`), `0x30001` usage (`0x40` menu, `0x30` power, `0xE9`/`0xEA` volume), `0x30002` down flag. (The page/usage selectors are the opposite of the earlier note; this was confirmed from the device log.)
Hold timing is SpringBoard's own `NSTimer` (menu 2.0 s, lock 2.5 s); it is not
encoded in the event.

## GSEvent record for touch

`GSEventCreateWithEventRecord(record)` allocates a CF object of
`payloadLength + 52` bytes and copies the record after the 8-byte CF base.
Record layout (base = record pointer):

| Offset | Field |
|---|---|
| `0x00` | type (`0xBB9` for touch; remapped via `0x3C`) |
| `0x04` | subtype |
| `0x10` | x (float) |
| `0x14` | y (float) |
| `0x18` | window context / destination port |
| `0x20` | window context id |
| `0x24` | hand info |
| `0x30` | payload length |
| `0x34` | payload (path info array) |
| `0x3C` | touch sub-usage |

`GSSendEvent(event, port)` delivers it; `GSSendSystemEvent(event)` targets
`PurpleSystemEventPort`. This is the remaining shell touch work.


## OS split

- **iOS 3.1.3**: SpringBoard owns HID, render server, display power and sleep.
- **iOS 4.2.1 / 5.1.1**: expected to still be SpringBoard-owned; not verifiable
  without those rootfs images. Keep the legacy backend behind capability flags.
- **iOS 6.1.6**: `backboardd` owns HID, render server, display power and the
  IOPMrootDomain sleep ack. The shell must be a client/observer only and must
  not advertise `com.apple.iohideventsystem` or `com.apple.CARenderServer`.
  The `IPCShellHost6` backend is deliberately a stub until a 4G rootfs exists.

## Safety rules baked into the code

1. `IPCShellRecovery` counts early exits; two in a row writes the `disable` flag.
2. The launcher (`/usr/libexec/classictouch-shell`) execs stock SpringBoard when
   `disable` or `shell.hold` exists.
3. Install creates `shell.hold`; `/usr/libexec/classictouch-shell-enable` opts in.
4. "Exit" execs the stock binary in the same process instead of falling into
   the `KeepAlive` loop.
5. Do not advertise a Mach name that has no handler. Unhandled names are left
   out of `SpringBoard-shell.plist` so clients fail fast.

## Root supervisor (`classictouch-shell-supervisor`)

The crash counter alone cannot catch a shell whose main thread hangs while the
process stays alive, and it originally false-triggered when a deploy restarted
the shell twice inside 10 s. The supervisor daemon closes both gaps.

| Piece | Behaviour |
|---|---|
| `com.n4vxn.classictouch-shell-supervisor.plist` | root LaunchDaemon, `RunAtLoad` + `KeepAlive` |
| `shell-healthy` | `IPCShellRecovery` writes its epoch 10 s after the UI is up |
| `shell-heartbeat` | rewritten every 5 s from the main `NSRunLoop` in common modes |
| `.restart-requested` | epoch written by `classictouch-shell-enable`/`disable`/postinst |
| `shell-exits` | unexpected PID changes with no recent restart request |

Boot path: once the `com.apple.SpringBoard` job has a PID, the shell has
`BOOT_WINDOW` (75 s) to write `shell-healthy`; a hard cap of 180 s from kernel
boot also applies. A hang is a live PID whose heartbeat is older than
`HB_TIMEOUT` (45 s). Either condition runs `fail_safe`: write `disable`, restore
`/System/Library/LaunchDaemons/com.apple.SpringBoard.plist` from
`SpringBoard.plist.stock`, and `launchctl unload/load` it. `classictouch-shell-enable`
puts the shell job back.

Intentional restarts inside `RESTART_GRACE` (60 s) are not counted by the
supervisor or the app crash counter, so a package upgrade plus
`classictouch-shell-enable` in one session cannot disable shell. Unexpected restarts
are counted, but the counter is cleared after `STABLE` (75 s) of health.

Verified on the device: `SIGSTOP` on the shell produced a stale heartbeat at
34 s, fail-safe restored stock SpringBoard, and `classictouch-shell-enable` restored the
shell. A real reboot started the shell healthy at boot +33 s with no fallback.

## Input tuning (HID wheel)

The shell drives the wheel from HID directly, so the UIKit wheel thresholds are
not used. Tunables live in `IPCClassicRootViewController.m`:

- **Sensitivity:** the Settings "Click Wheel Sensitivity" value now selects the
  angular detent (Very Low 0.60, Low 0.52, Medium 0.45, High 0.38 rad). At a
  mid-ring radius of ~62 px this is ~24-39 px of finger travel per row.
- **Move threshold:** HID moves are forwarded after 4 px (was 16 px); the main
  loop coalesces any that pile up.
- **Render cadence:** the bridge flushes at most every 50 ms for moves and
  always for down/up. `setPreviewType:` no longer forces a synchronous
  full-canvas draw when the type is unchanged, which was the main per-detent
  cost.
- **Logging:** diagnostics (startup, library, keyboard/button events and
  standby) are off by default. Create
  `/var/mobile/Library/ClassicTouch/debug` to write `/tmp/classictouch.log`
  (capped at 256 KiB). Per-sample digitizer tracing was removed for release;
  log only lifecycle events and one-shot warnings.
- **Transitions:** page push, Now Playing fades, Cover Flow album flip and the
  preview art crossfade/pan are enabled in shell mode. The earlier
  `IPCShellMode()` short-circuits were removed once the HID bridge made
  `CATransaction` commits reliable.

## iTunes sync and SpringBoardServices

Host-side check with `libimobiledevice` while the shell owned the job:

| Layer | Result |
|---|---|
| lockdown / pairing | `ideviceinfo` returns the full device record, `TrustedHostAttached: true` |
| AFC (`com.apple.afc`) | read/write/delete of a test file under `/` succeeded |
| legacy backup (`com.apple.mobilebackup`) | `idevicebackup` completed: 37 files, "Backup Successful" |
| `com.apple.mobilebackup2` | unsupported by iOS 3.1.3 itself (service is iOS 4+), not a shell fault |

The stock job also advertises `com.apple.springboard.services`,
`com.apple.springboard.watchdogserver`, `com.apple.SBUserNotification`,
`com.apple.springboard.remotenotifications` and `com.apple.smsserver`. The
shell job deliberately does **not**: the system data-sync path does not use SBS,
and advertising a Mach name with no implementing server would make clients hang
instead of failing fast. Clients that do use SBS are stock UI apps
(`Preferences`, `MobileMusicPlayer`, `Cydia`) and a few daemons
(`dataaccessd`, `iapd`, `OTASyncAgent`), which are not part of the ClassicTouch
flow. So SBS is intentionally out of scope; implementing it would be a separate
MIG server, not a plist entry.

## Shell UX: switching, standby and buttons

Settings now distinguishes relaunch from leaving the shell:

| Row | Action |
|---|---|
| Restart ClassicTouch Shell | `IPCShellRecovery markCleanExit` + `exit(0)`; launchd respawns the shell |
| Exit to Stock iOS | writes `request-stock`; supervisor restores the real stock launchd job |
| Standby | cycles Off / 30s / 1m / 2m / 5m / 10m (default 2m) |
| Restart Device | writes `request-reboot`; supervisor runs `/sbin/reboot` |
| Power Off | writes `request-poweroff`; supervisor runs `/sbin/halt` |
| Return to ClassicTouch Shell | shown in the standalone app on stock; writes `request-resume`; supervisor runs `classictouch-shell-enable` |

The supervisor handles the request files in both its monitor and standby loops,
so switching back to ClassicTouch Shell needs no SSH. Exiting to stock restores
`SpringBoard.plist.stock`, which gives Preferences/Cydia the full stock set of
SpringBoard Mach services.

Standby is driven from the main run loop: idle -> dim -> blank after 8s. Any
touch, wheel move, menu/lock or volume press resets it; a touch while blanked
only wakes the screen and is swallowed. On the 1G the panel can clamp a plain
brightness-0 request while the device is awake, so blanking also puts an
opaque black cover over the key window. That makes standby visually fully off
and is removed on wake. A short power press toggles standby; a
2.5s hold opens the power menu. The home button is MENU/back (2s hold returns to
the root).

Button callbacks from `IOHIDEventSystemOpen` arrive on the HID pthread. They are
dispatched to the main thread before touching UIKit/audio, and menu/lock are
debounced because UIKit's GSEvent overrides can deliver the same press too.
Volume is handled on the key-down edge only, so a press is one step on models
with volume buttons.
