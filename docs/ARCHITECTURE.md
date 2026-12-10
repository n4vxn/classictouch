# ClassicTouch / ClassicTouch Shell architecture

This document explains how the code is layered, how a boot and an input event
flow through it, how the packages are built, and how to add another iPod model
or OS backend without touching unrelated code.

## Product surfaces

| Surface | Package | What it is |
|---|---|---|
| ClassicTouch | `com.n4vxn.classictouch` | Standalone app + optional MobileSubstrate SpringBoard overlay. |
| ClassicTouch Shell | `com.n4vxn.classictouch.shell` | Replaces the `com.apple.SpringBoard` launchd job with the ClassicTouch shell, keeping stock SpringBoard as recovery. Includes a small Return to Shell app. |

Both debs ship the same app code. The shell bundle is a second copy of the app
with bundle id `com.apple.springboard` and `NSPrincipalClass=SpringBoard`.

## Repository map

```
src/ClassicTouch/
  App/
    main.m, IPCAppDelegate.*        app lifecycle, window, shell/standalone composition
    IPCShellApplication.*           UIApplication subclass; hardware GSEvent bridge
    SpringBoard.*                   principal class for the shell job
    IPCClassicRootViewController.*  navigation, actions, playback, system delegate
    IPCMenuBuilder.*                builds menu screens (structure only)
    IPCTweak.*                      overlay MobileSubstrate overlay
  Input/
    IPCWheelInputController.*       HID touch stream -> press/scroll/tap
  ClassicTouchReturn/
    main.m, IPCReturnAppDelegate.*  tiny stock-mode Return to Shell app
  Platform/
    IPCHIDSystem.*                  owns IOHIDEventSystem; buttons + digitizer
    IPCShellHost.*                  runtime + backend protocols/factory
    IPCShellHost3.*                 iPhone OS 3.x backend (HID/display owner)
    IPCShellHost6.*                 iOS 6/backboardd backend (stub)
    IPCStandbyController.*          idle/dim/blank/wake + black cover
    IPCShellRecovery.*              safety flags, request files, handoff
    IPCDeviceProfile.*              per-model metrics/assets
    IPCHapticDriver.*               piezo/speaker feedback
  Media/
    IPCMediaLibrary.*               library scan/fallback, ID3 APIC artwork
    IPCMediaPlayerEngine.*          AVAudioPlayer wrapper/queue
    IPCAudioController.*            playback state + library grouping
    IPCMenuModels.*                 media item, row, screen models
  Support/
    IPCCommon.h                     shared constants/inlines
    IPCDiagnostics.*                gated, capped logging
    IPCSettings.*                   persisted settings/defaults
    IPCFeedback.*                   click/vibrate facade
  Theme/                            colors, layout metrics, assets
  UI/                               wheel, split menu, cover flow, now playing, status bar
shell/                              payload, supervisor, enable/disable scripts
scripts/                            build_v1, package_v1, package_shell
docs/                               RE notes + this architecture guide
tools/                              dev-only validation utilities (not shipped)
```

## Boot flow (ClassicTouch Shell)

1. launchd starts the `com.apple.SpringBoard` job.
2. `ProgramArguments` is `/usr/libexec/classictouch-shell` (launcher).
3. The launcher `exec`s the stock SpringBoard binary if `disable` or
   `shell.hold` exists; otherwise it `exec`s
   `/Applications/ClassicTouchShell.app/ClassicTouch --shell`.
4. UIKit instantiates the `SpringBoard` principal class, a subclass of
   `IPCShellApplication`. `IPCAppDelegate` creates the window and the root view
   controller.
5. `IPCShellRuntime startWithRoot:` asks `IPCShellHostFactory` for the backend:
   - iOS 3.x → `IPCShellHost3`: owns HID, render server, display power.
   - BackBoardServices/backboardd present → `IPCShellHost6` (stub; returns NO,
     so the app hands off to stock).
6. `IPCShellHost3` opens `IOHIDEventSystem`, starts the HID bridge, and starts
   `IPCShellPower3`.
7. The runtime creates `IPCStandbyController` with the host's power driver.
8. The root creates `IPCWheelInputController` (enabled only in shell mode) and
   `IPCMenuBuilder`.

`IPCShellRecovery` writes `shell-healthy`/`shell-heartbeat`; the root
`classictouch-shell-supervisor` daemon watches them and falls back to the stock job if
the shell never starts or its main thread hangs.

## Input path

### Touch / wheel

```
IOHIDEventSystem (HID pthread)
  -> IPCHIDSystem.handleRawEvent:
       digitizer child -> x/y/touching
       phase: 0 down, 6 move, 1 up
  -> IPCShellEvent3 digitizerTouches:...
       coalesces moves (>= 2 px), pushes one pending sample
  -> main run loop CFRunLoopSource
  -> IPCHIDTouchNotification (x/y/phase)
  -> IPCWheelInputController (main thread)
       down: zone, press effect
       move: angle delta, radius normalisation, detent
       up:   tap zone, or finish drag
  -> IPCWheelInputDelegate
  -> IPCClassicRootViewController navigation / playback
```

The controller reads the wheel's `wheelRect` for the centre/radius and
`zoneForHIDPoint:` for the ring/centre/cardinal zones. Rotation is normalised
by finger radius so the same travel scrolls the same amount near the inner and
outer edge. Detent size follows `IPCSettings.wheelSensitivity`.

The UIKit `touchesBegan/Moved/Ended` path remains for the standalone app and
ClassicTouch overlay. In shell mode `wheel.userInteractionEnabled = NO` and the HID
controller is enabled.

### Hardware buttons

```
IOHIDEventSystem keyboard type 3
  page 0x0C, usage 0x40 menu / 0x30 power / 0xE9,0xEA volume
  -> IPCHIDSystem -> IPCShellEvent3
  -> main thread (performSelectorOnMainThread)
  -> IPCShellRuntime (debounced)
       menu tap/hold -> root navigation
       lock tap/hold -> IPCStandbyController / power alert
       volume        -> IPCAudioController
```

On 3.1.3 the page selector is `0x30000` and the usage selector is `0x30001`
(the opposite of an early note; confirmed on hardware). `IPCShellApplication`
also implements the UIApplication GSEvent selectors as a compatibility path;
the runtime debounces both sources so a press is never handled twice.

### Other models

A new backend only needs to deliver down/move/up samples with window
coordinates and the same button meanings. It can reuse
`IPCWheelInputController` and `IPCShellRuntime`; only the platform host and
input driver change.

## Display / standby

`IPCPowerDisplayDriver` is the display seam (`setBacklightLevel:`, `dim`,
`undim`, `screenOff`, `screenOn`, `batteryLevel`, `isCharging`, `reboot`,
`halt`). `IPCShellHost3` implements it via HID `DisplayBrightness` /
`DisplayBrightnessFactor`; a future backboardd backend can implement it
differently.

`IPCStandbyController` owns idle timing: idle → dim → blank after 8 s, wake on
input, power-button toggle, settings reload. On the 1G the panel clamps a pure
brightness-0 request while awake, so blanking also adds an opaque black view
over the key window; wake removes it. Any touch/menu/lock/volume press resets
the timer; a touch on a blanked screen only wakes it and is swallowed.

Blank and wake post `IPCStandbyDidBlankNotification` /
`IPCStandbyDidWakeNotification`. Observers stop the 0.5 s tick, album-art pan
cycle and Now Playing marquee while blanked, and release the
`NoIdleSleepAssertion` when nothing is playing and the device is unplugged so
the kernel can idle-sleep. `sleeping` is written first so the supervisor does
not interpret the suspended shell as a hang.

## UI / navigation

`IPCClassicRootViewController` owns the navigation stack and user actions. It
does not build menu rows: `IPCMenuBuilder` returns `IPCMenuScreen` objects with
a `kind`, rows, and a `payload` (song array) where a rebuild needs context.
`refreshCurrentLibraryScreen` switches on `kind`, not display titles.

`IPCClassicView` renders the split menu, list, preview pane, status bar and
Cover Flow, and owns page/Now Playing/Cover Flow transitions. `IPCWheelControlView`
renders the wheel and its press effect. `IPCNowPlayingView`,
`IPCCoverFlowView`, `IPCCoverFlowAlbumView` and `IPCBatteryView` are focused
UI components.

## Media

`IPCMediaLibrary` prefers `MPMediaQuery` when available; on iPhone OS 3.1.3 it
scans `/var/mobile/Media/iTunes_Control/Music`, parses ID3 tags and extracts
ID3v2 `APIC` cover art. `IPCMediaItem.artworkWithSize:` caches thumb/medium
variants. `IPCAudioController` wraps `IPCMediaPlayerEngine` (AVAudioPlayer),
persists queue/position and exposes grouped artists/albums/playlists.
`IPCMenuModels` holds the data models only.

## Settings and persistence

`IPCSettings` reads `ipc.*` keys from
`/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist` first, then the
shell's `NSUserDefaults`, then documented defaults. Wheel size/sensitivity,
Cover Flow, click sound, vibration, split screen and standby live here.
`IPCMenuBuilder.settingsScreen` mirrors these values in rows; actions call the
corresponding `cycle*`/toggle and save.

## Safety / recovery contract

Control files live in `/var/mobile/Library/ClassicTouch` (owned by mobile):

| File | Writer | Meaning |
|---|---|---|
| `disable` | crash counter, supervisor, Exit to Stock, classictouch-shell-disable | force stock launcher path |
| `shell.hold` | install, classictouch-shell-disable | shell opt-in gate |
| `shell-crashes` | app startup | consecutive unhealthy starts (3 = disable) |
| `shell-healthy` | app at +10 s | UI reached the run loop |
| `shell-heartbeat` | app every 20 s | main-thread liveness |
| `sleeping` | app before releasing the idle-sleep assertion | intentional suspend marker |
| `shell-exits` | supervisor | unexpected PID changes |
| `.restart-requested` | enable/disable/install/Restart Shell | restart is intentional |
| `request-stock` | Exit to Stock iOS | supervisor restores stock apps + the real stock job |
| `request-resume` | Return to Shell | supervisor re-strips apps + runs classictouch-shell-enable |
| `request-reboot` / `request-poweroff` | Settings / power menu | supervisor runs reboot/halt |
| `debug` | user | enable `/tmp/classictouch.log` |

The supervisor runs as root, applies a boot health window and heartbeat
timeout, restores `SpringBoard.plist.stock` on failure, and executes the
request files. `classictouch-shell-enable` restores `SpringBoard-shell.plist`;
`classictouch-shell-disable` sets the flags and lets the launcher run stock.
`classictouch-shell-switch stock|shell` is the higher-level mode switch: stock
restores the real stock job and moves the stock apps back from
`/Library/ClassicTouchBackup`; shell re-strips them and calls
`classictouch-shell-enable`. `status`/`toggle` are provided too.

## Build and packaging

Prerequisites: iPhone OS 3.1.3 SDK at `work/sdk/iPhoneOS3.1.3.sdk`, `clang`,
and `ldid` (signing).

```sh
make app                     # build fat app + overlay dylib (build_v1.sh)
make assets                  # render theme PNGs
make deb                     # ClassicTouch deb (package_v1.sh)
make deb-shell               # ClassicTouch Shell deb (package_shell.sh)
```

`build_v1.sh` compiles the shared `COMMON` objects once per armv6/armv7, links
the app and the dylib, signs with `ldid`, and copies the app bundle. The shell
package copies the app, rewrites bundle id/display name/principal class, signs
with the shell entitlements, and adds the launcher, supervisor, recovery job,
strip/restore scripts, default prefs template and on-device README.

Deb installs are opt-in: `postinst` writes `shell.hold`; `classictouch-shell-enable`
removes it. `classictouch-shell-disable` is always safe. The tweak package keeps its
overlay `.off` automatically when the ClassicTouch Shell is installed.

## Extending

### Add an iPod model

1. Add a `IPCDeviceProfile` row with product type, screen scale, wheel metrics
   and cover-flow cache limit.
2. Verify the wheel geometry (`wheelDiameter`, `centerDiameter`) and theme
   assets at that scale.
3. Add the model to `docs` and test the app both standalone and as the shell.
4. HID field usage/page and backlight ownership are OS-level, not model-level.

### Add an OS backend

1. Create `IPCShellHostN` conforming to `IPCShellHost` and its event/power
   protocols. Do not advertise Mach services you do not implement.
2. Add backend detection to `IPCShellHostFactory` (artifact/framework probe
   first, version fallback).
3. Implement an input driver (HID or backboardd observer) that delivers
   down/move/up and button meanings; reuse `IPCWheelInputController` and
   `IPCShellRuntime`.
4. Implement `IPCPowerDisplayDriver` for that OS (backlight/standby ownership).
5. Update the launchd job MachServices and entitlements for that OS.
6. Add a `classictouch-shell-enable` compatibility gate and document the support matrix.

The iOS 6 backend (`IPCShellHost6`) is a stub: it returns `NO` so the app
hands off to stock. Implement `startWithDelegate:`, `eventHost` and
`powerDisplayDriver` before enabling it.

### Add a UI component or setting

- Settings: add a key to `IPCSettings` (load/save/default/title), a row in
  `IPCMenuBuilder`, an action enum + handler in the root.
- Theme: add assets to `Resources/` and a `IPCThemeManager` lookup; layout
  metrics come from `IPCDeviceProfile`.
- Menu: build screens in `IPCMenuBuilder`, set `kind`/`payload`, handle the
  action in the root.

## Debugging

Release builds are silent. Create `/var/mobile/Library/ClassicTouch/debug` and
relaunch to write `/tmp/classictouch.log` (capped at 256 KiB). Keep log calls to
lifecycle and one-shot warnings; never log per touch/sample. The supervisor
writes its own log at `/var/mobile/Library/ClassicTouch/supervisor.log`.
`tools/sendtouch` is a development-only GSEvent/HID validation utility; it is
not included in either deb.

## Conventions

- UI and timers on the main thread; HID callbacks are marshalled to main.
- Platform ownership lives behind protocols (`IPCShellHost`,
  `IPCEventHost`, `IPCPowerDisplayDriver`); UI never touches IOKit directly.
- No guessed private APIs: record the symbol/field evidence in
  `docs/shell-shell-RE.md` (or a new RE note) and keep a fallback.
- No ARC: follow the existing retain/release style; IBOutlets are not used.
- Prefer semantic names (`IPCLog`, `IPCWheelInputController`) over generic
  helpers; document ownership and threading in headers.
