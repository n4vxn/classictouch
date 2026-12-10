# Contributing

ClassicTouch ships two packages from one source tree:

- `com.n4vxn.classictouch` — app + SpringBoard overlay
- `com.n4vxn.classictouch.shell` — SpringBoard replacement shell

They share the same UI, media library, input and settings code. A change that
lands in one package almost always changes the other, and the shell package
literally copies the built app into `ClassicTouchShell.app`. Treat them as one
product.

## The shared-source rule

**Every change must be built for both packages before it is considered done.**
Shared UI/media/input/settings changes need a full test in both modes. A
mode-specific change (for example, only the overlay hook or only the shell
supervisor) needs a full test of the affected mode plus a boot/UI/exit smoke
test of the other.

Do not:

- merge a UI/media/settings change after testing only the overlay;
- release one `.deb` without the other;
- bump one package version without the other;
- publish two builds with the same `VERSION` (apt will not see an update);
- ship a shell `.deb` built before the latest app change.

## Upgrade-safe packaging

Users install these with `dpkg -i` or an apt repo, so packaging must be
idempotent and upgrade-aware:

- Never ship a user-editable settings file as a package-owned file. Ship a
  template and copy it only when absent; otherwise dpkg resets settings on
  every upgrade.
- `postinst` must detect an upgrade (dpkg passes the old version as `$2`) and
  preserve the current mode instead of forcing stock or shell.
- Package scripts must be re-runnable: repeated installs must not lose the
  stock job backup or leave the overlay in the wrong state.
- Keep the MobileSubstrate overlay disabled exactly while the shell owns the
  `com.apple.springboard` bundle id. `classictouch-shell-enable`, `-disable`,
  `-switch` and the supervisor fail-safe all maintain this invariant.

The shell package is only as new as the `build/ClassicTouch.app` it was packaged
from. Rebuilding only one package is how they drift out of sync.

## Definition of done

- `make release-check` passes.
- The app/overlay package is installed cleanly and tested.
- The shell package is installed cleanly, enabled, and tested.
- Cover Flow, power blank/wake, brightness, library, playback, switching back to
  stock and uninstall have been checked in the mode(s) affected by the change.
- Documentation and the device support matrix are updated if behaviour or
  supported targets changed.

The full release checklist is in [docs/RELEASE.md](docs/RELEASE.md).

## Build and check

```sh
make app
make deb
make deb-shell
make release-check
```

`make release-check` builds both packages from the current tree, verifies the
bundle, checks that both packages contain the same compiled app code, and prints
the artifact hashes. It cannot perform the on-device tests; do those from
[docs/RELEASE.md](docs/RELEASE.md).

## Commit notes

- Keep classic naming: ClassicTouch / ClassicTouch Shell only.
- Mention both modes in the commit when shared code changed.
- If a change is deliberately overlay-only or shell-only, say so in the commit
  and in the release notes.
