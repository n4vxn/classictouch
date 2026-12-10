# Release checklist

ClassicTouch builds two packages from one source tree:

- `com.n4vxn.classictouch` — app + SpringBoard overlay
- `com.n4vxn.classictouch.shell` — SpringBoard replacement shell

They share the UI, media library, input and settings code, and the shell package
copies the app built by `build_v1.sh`. A release is only valid when **both**
packages are built from the same commit and both are tested.

## 1. Freeze the source

- [ ] `git status` is clean, or the release commit is recorded.
- [ ] The root `VERSION` file is the version being released. Both packaging
      scripts read it, and `make release-check` verifies both packages match it.
      It must be **greater** than the last published version: apt/dpkg compare
      `Version`, so rebuilding the same number is not an upgrade for users.
- [ ] Docs and the [device support matrix](DEVICE-SUPPORT.md) reflect the
      release.

## 2. Build both packages together

Always build both, even if only one package changed:

```sh
make release-check
```

This runs the build, verifies the app/dylib layout, extracts both debs, checks
that both packages carry the same `CTBuildID`, compares the app binary's
`__TEXT` in both packages, and prints SHA-256 hashes. It also refuses to run on
a dirty working tree and refuses mismatched package versions.

If it reports a `__TEXT` mismatch, the shell package was built from an older
`build/ClassicTouch.app`. Rebuild both; do not ship it.

## 3. Clean test: ClassicTouch (App + Overlay)

Use the SSH flow from [INSTALL-APP.md](INSTALL-APP.md), not a shortcut.

- [ ] Remove shell and app packages; confirm stock SpringBoard and stock apps.
- [ ] Install `com.n4vxn.classictouch_<version>_iphoneos-arm.deb`.
- [ ] Respring. Confirm the overlay appears and the log shows the library
      loaded (songs/artists/albums).
- [ ] Scroll Cover Flow and confirm it is smooth (no stutter when moving).
- [ ] Open albums, Now Playing, cover art; check playback.
- [ ] Check wheel/touch, SELECT, MENU, Home.
- [ ] Settings → Exit to SpringBoard returns to stock SpringBoard.
- [ ] If a previous release is available: install it first, customise a
      setting (or edit the prefs plist), then upgrade to this build with
      `dpkg -i`. Confirm the version in `dpkg -s` advanced and the setting was
      **not** reset. This exercises the `preinst` migration that carries the
      prefs from a package-owned file (1.0) to a user-owned file (1.1+).
- [ ] Confirm the overlay is enabled when the shell is absent/inactive and
      `.off` while the shell is active.
- [ ] Uninstall the app package and confirm stock SpringBoard remains.

## 4. Clean test: ClassicTouch Shell

Use the SSH flow from [INSTALL-SHELL.md](INSTALL-SHELL.md).

- [ ] Remove the app package; confirm stock SpringBoard and stock apps.
- [ ] Install `com.n4vxn.classictouch.shell_<version>_iphoneos-arm.deb`.
- [ ] Confirm it installs **disabled** (`shell hold` present, stock UI still
      running, lean app set).
- [ ] Run `/usr/libexec/classictouch-shell-enable`; wait for
      `shell-healthy`/`shell-heartbeat`.
- [ ] Upgrade test: with the shell active, `dpkg -i` a newer build and confirm
      it auto-restarts in shell mode (`shell hold: absent`, healthy heartbeat,
      `dpkg -s` shows the new version) and settings persist.
- [ ] Upgrade test: switch to stock, upgrade again, and confirm it stays on
      stock (`shell hold: present`) instead of silently reactivating.
- [ ] Confirm the log shows the library loaded.
- [ ] Scroll Cover Flow and confirm it is smooth.
- [ ] Power short-press: panel goes completely dark; power again wakes it.
- [ ] Brightness slider changes the actual backlight and persists.
- [ ] Standby dims/blanks and input wakes it.
- [ ] Playback, Now Playing, Cover Flow album open.
- [ ] Settings → Exit to Stock iOS restores SpringBoard and stock apps.
- [ ] ClassicTouch Return / Settings → Return to Shell comes back.
- [ ] `classictouch-shell-switch stock` then `shell` round-trips cleanly.
- [ ] Uninstall the shell; confirm stock job, stock apps and stock SpringBoard
      are restored. Reinstall/enable for the final device state if needed.

On a 1G, also confirm blanking in a dark room: brightness at 0 is not enough;
the window-server blank must actually make the panel dark.

## 5. Artifact hashes

Record the SHA-256 of both debs from `make release-check` (or `shasum -a 256
build/*.deb`) in the release notes.

## 6. Release only if both passed

| App/overlay | Shell | Result |
|---|---|---|
| pass | pass | Release both. |
| fail | pass | Do not release; fix the app first. |
| pass | fail | Do not release; fix the shell first. |
| not tested | pass | Not a release. |

Partial releases are not allowed. If a package is deliberately not shipped for a
release, say so explicitly and remove it from the artifacts; do not leave a
stale package next to a new one.

## 7. Versioning

- Increase `VERSION` for every published build; both packages read it.
- Bump both package versions together (they are always the same).
- Tag the commit that `make release-check` was run from.
- Attach both `.deb` files (and hashes) to the release.
- Update the README/device support matrix if the supported targets changed.
