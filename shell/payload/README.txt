ClassicTouch Shell (tech preview)
=================================

This package installs the ClassicTouch shell so it can replace stock
SpringBoard on an iPod touch 1G running iPhone OS 3.1.3 (build 7E18).

It is installed DISABLED on purpose. Stock SpringBoard keeps running until you
opt in, so a bad install never leaves the device without a UI. The install also
moves a set of stock apps/locales into /Library/ClassicTouchBackup to leave the
lean shell app set; Exit to Stock iOS or uninstalling the package restores them.

Activate the shell
------------------
Over SSH (OpenSSH must be installed):

    /usr/libexec/classictouch-shell-enable

The device relaunches into ClassicTouch. If the shell fails to become healthy,
the supervisor automatically switches back to stock SpringBoard (the lean app
set stays until you run "classictouch-shell-switch stock" or re-enable).

Switching without SSH
---------------------
Inside ClassicTouch: Settings -> Exit to Stock iOS. The supervisor restores
the real stock SpringBoard launchd job and moves the stripped stock apps back
(so SpringBoard, Preferences/Cydia and the rest are fully available). To come
back, open "ClassicTouch Return" from the stock home screen and tap
"Return to Shell"; if the full ClassicTouch app is installed, you can also use
Settings -> Return to Shell. The supervisor re-strips the lean app set.

Over SSH you can switch the whole mode, including the stock app set:

    /usr/libexec/classictouch-shell-switch stock   # normal SpringBoard + stock apps
    /usr/libexec/classictouch-shell-switch shell   # ClassicTouch Shell + lean apps
    /usr/libexec/classictouch-shell-switch status
    /usr/libexec/classictouch-shell-switch toggle

"apply" and "revert" are aliases for stock and shell.

Settings also has Restart Shell (clean relaunch of the shell), Standby
(auto-dim/off timeout), Restart Device and Power Off. Hold the power button for
the same power menu; a short press blanks/wakes the screen. The home button is
MENU/back (hold returns to the root screen); volume is handled on models that
have volume buttons.

Return to stock SpringBoard over SSH
------------------------------------
    /usr/libexec/classictouch-shell-disable   # stock UI; apps stay lean
    /usr/libexec/classictouch-shell-switch stock  # stock UI + stock apps

"classictouch-shell-disable" only switches the UI back; the stock apps remain
in /Library/ClassicTouchBackup. Use "classictouch-shell-switch stock" when you
want the normal app set as well.

Remove the package
------------------
    dpkg -r com.n4vxn.classictouch.shell

The stock SpringBoard binary and its launchd job are kept as the recovery path.
"/usr/libexec/classictouch-shell-disable" is always safe to run, even with no shell
running.

Troubleshooting
---------------
- If the device boots to stock SpringBoard after an update, run
  "/usr/libexec/classictouch-shell-enable" again.
- A failed shell writes /var/mobile/Library/ClassicTouch/disable. Remove that
  file (or run classictouch-shell-enable) after fixing the cause.
- Logs: /var/mobile/Library/ClassicTouch/supervisor.log
- Verbose app logging is off by default. Create
  /var/mobile/Library/ClassicTouch/debug and relaunch to enable it.

Supported target
----------------
iPod touch 1G (iPod1,1), iPhone OS 3.1.3 only. iOS 3-5 on other iPods still use
the legacy SpringBoard-owned path but are untested; iOS 6+ uses backboardd and
the IPCShellHost6 backend is not implemented. Do not install this on other
models or firmware versions yet.
