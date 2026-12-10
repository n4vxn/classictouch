#!/bin/bash
# Build the ClassicTouch Shell package. This replaces the SpringBoard job
# with the ClassicTouch app and keeps stock SpringBoard as the recovery path.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/ClassicTouch.app"
RETURN_APP="build/ClassicTouchReturn.app"
[ -x "$APP/ClassicTouch" ] || { echo "run scripts/build_v1.sh first" >&2; exit 1; }
[ -x "$RETURN_APP/ClassicTouchReturn" ] || { echo "run scripts/build_v1.sh first" >&2; exit 1; }

ROOT="build/shell-deb-root"
DEB="build"
VERSION="$(cat VERSION)"
PKG="com.n4vxn.classictouch.shell"
rm -rf "$ROOT" work/shell-deb
mkdir -p "$ROOT/Applications" "$ROOT/Library/ClassicTouch" \
         "$ROOT/Library/LaunchDaemons" \
         "$ROOT/usr/libexec" "$ROOT/var/mobile/Library/Preferences" \
         "$ROOT/DEBIAN" work/shell-deb

# UIKit registers <bundle-id>.UIKit.migserver. The job advertises
# com.apple.springboard.UIKit.migserver, so the shell bundle must use the stock
# bundle id. The standalone ClassicTouch.app keeps its own id.
cp -R "$APP" "$ROOT/Applications/ClassicTouchShell.app"
# Small return-to-shell app shown on stock SpringBoard. It has one button and
# writes the supervisor's request-resume file; the full ClassicTouch app is
# only part of the separate ClassicTouch package.
cp -R "$RETURN_APP" "$ROOT/Applications/ClassicTouchReturn.app"
chmod 755 "$ROOT/Applications/ClassicTouchReturn.app/ClassicTouchReturn"
plutil -replace CFBundleIdentifier -string com.apple.springboard \
       "$ROOT/Applications/ClassicTouchShell.app/Info.plist"
plutil -replace CFBundleDisplayName -string SpringBoard \
       "$ROOT/Applications/ClassicTouchShell.app/Info.plist"
# UIKit's system-app/event-pump path checks NSPrincipalClass; it must match the
# stock SpringBoard principal, not the standalone ClassicTouch class.
plutil -replace NSPrincipalClass -string SpringBoard \
       "$ROOT/Applications/ClassicTouchShell.app/Info.plist"
if command -v ldid >/dev/null 2>&1; then
  ldid -S"shell/payload/ClassicTouchShell.entitlements" \
       "$ROOT/Applications/ClassicTouchShell.app/ClassicTouch" || true
fi
cp shell/payload/SpringBoard-shell.plist "$ROOT/Library/ClassicTouch/"
cp shell/payload/classictouch-shell "$ROOT/usr/libexec/"
cp shell/payload/classictouch-shell-enable "$ROOT/usr/libexec/"
cp shell/payload/classictouch-shell-disable "$ROOT/usr/libexec/"
cp shell/payload/classictouch-shell-supervisor "$ROOT/usr/libexec/"
cp shell/payload/classictouch-shell-switch "$ROOT/usr/libexec/"
cp shell/payload/com.n4vxn.classictouch-shell-supervisor.plist \
   "$ROOT/Library/LaunchDaemons/"
cp shell/payload/strip-apps-static.sh "$ROOT/Library/ClassicTouch/"
cp shell/payload/restore-apps-static.sh "$ROOT/Library/ClassicTouch/"
cp shell/payload/README.txt "$ROOT/Library/ClassicTouch/"
# Shipped as a template; postinst only copies it when no preferences exist so
# an existing ClassicTouch install keeps its settings.
cp shell/payload/com.n4vxn.classictouch.plist \
   "$ROOT/Library/ClassicTouch/com.n4vxn.classictouch.default.plist"
touch "$ROOT/Library/ClassicTouch/shell"

chmod 755 "$ROOT/usr/libexec/classictouch-shell" \
          "$ROOT/usr/libexec/classictouch-shell-enable" \
          "$ROOT/usr/libexec/classictouch-shell-disable" \
          "$ROOT/usr/libexec/classictouch-shell-supervisor" \
          "$ROOT/usr/libexec/classictouch-shell-switch" \
          "$ROOT/Library/ClassicTouch/strip-apps-static.sh" \
          "$ROOT/Library/ClassicTouch/restore-apps-static.sh"
chmod 644 "$ROOT/Library/ClassicTouch/SpringBoard-shell.plist" \
          "$ROOT/Library/ClassicTouch/shell" \
          "$ROOT/Library/ClassicTouch/README.txt" \
          "$ROOT/Library/ClassicTouch/com.n4vxn.classictouch.default.plist" \
          "$ROOT/Library/LaunchDaemons/com.n4vxn.classictouch-shell-supervisor.plist"

cat > "$ROOT/DEBIAN/control" <<EOF
Package: $PKG
Name: ClassicTouch Shell
Version: $VERSION
Architecture: iphoneos-arm
Description: ClassicTouch Shell - replaces the SpringBoard UI with ClassicTouch, keeps stock SpringBoard as the recovery path, and includes a small Return to Shell app. Targets iPod touch 1G on iPhone OS 3.1.3. Installed disabled; run /usr/libexec/classictouch-shell-enable over SSH to activate.
Maintainer: n4vxn
Author: n4vxn
Section: System
Depends: firmware (>= 3.1), firmware (<< 4.0)
EOF

cat > "$ROOT/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
STOCK=/System/Library/LaunchDaemons/com.apple.SpringBoard.plist
BACKUP=/Library/ClassicTouch/SpringBoard.plist.stock
D=/var/mobile/Library/ClassicTouch
OVERLAY=/Library/MobileSubstrate/DynamicLibraries

mkdir -p /Library/ClassicTouch "$D"
chown 501:501 "$D" 2>/dev/null || true
chmod 755 "$D"

# dpkg passes the previously configured version as $2. An upgrade must
# preserve the user's mode: an active shell stays active, and a device that
# was deliberately switched to stock stays on stock.
WAS_ACTIVE=0
if [ -n "$2" ] && [ ! -e /Library/ClassicTouch/shell.hold ] &&
   [ ! -e "$D/disable" ] &&
   grep -q 'classictouch-shell' "$STOCK" 2>/dev/null; then
  WAS_ACTIVE=1
fi
if [ "$WAS_ACTIVE" = 1 ]; then
  rm -f /Library/ClassicTouch/shell.hold
else
  # Fresh install (or a deliberate stock mode): stay opt-in.
  touch /Library/ClassicTouch/shell.hold
fi

# The stock SpringBoard recovery path still loads the wallpaper at boot.
if [ -e /Library/ClassicTouchBackup/rootfs/Library/Wallpaper ]; then
  mv /Library/ClassicTouchBackup/rootfs/Library/Wallpaper /Library/
fi

# Save the real stock job once. Never save the shell job as "stock": if the
# backup is lost while the shell is active, saving the current job would make
# the fail-safe restore the shell instead of recovery.
if [ ! -e "$BACKUP" ]; then
  if grep -q 'classictouch-shell' "$STOCK" 2>/dev/null; then
    echo "warning: $BACKUP is missing and the current job is the shell; not saving it as stock" >&2
  else
    cp "$STOCK" "$BACKUP"
  fi
fi
cp /Library/ClassicTouch/SpringBoard-shell.plist "$STOCK"
chmod 644 "$STOCK"
chmod 755 /usr/libexec/classictouch-shell /usr/libexec/classictouch-shell-supervisor /usr/libexec/classictouch-shell-switch
chmod 644 /Library/LaunchDaemons/com.n4vxn.classictouch-shell-supervisor.plist
mkdir -p /var/mobile/Library/Preferences
PREFS=/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist
# Ship working defaults, but never overwrite an existing ClassicTouch install.
if [ ! -e "$PREFS" ] && [ -e /Library/ClassicTouch/com.n4vxn.classictouch.default.plist ]; then
  cp /Library/ClassicTouch/com.n4vxn.classictouch.default.plist "$PREFS"
fi
chown 501:501 "$PREFS" 2>/dev/null || true
chmod 600 "$PREFS" 2>/dev/null || true

# MobileSubstrate must inject the overlay exactly when stock SpringBoard owns
# the com.apple.springboard bundle id, never into the shell process.
disable_overlay() {
  if [ -e "$OVERLAY/ClassicTouchSB.plist" ]; then
    mv "$OVERLAY/ClassicTouchSB.plist" "$OVERLAY/ClassicTouchSB.plist.off" 2>/dev/null || true
  fi
  if [ -e "$OVERLAY/ClassicTouchSB.dylib" ]; then
    mv "$OVERLAY/ClassicTouchSB.dylib" "$OVERLAY/ClassicTouchSB.dylib.off" 2>/dev/null || true
  fi
}
enable_overlay() {
  if [ -e "$OVERLAY/ClassicTouchSB.plist.off" ] && [ ! -e "$OVERLAY/ClassicTouchSB.plist" ]; then
    mv "$OVERLAY/ClassicTouchSB.plist.off" "$OVERLAY/ClassicTouchSB.plist" 2>/dev/null || true
  fi
  if [ -e "$OVERLAY/ClassicTouchSB.dylib.off" ] && [ ! -e "$OVERLAY/ClassicTouchSB.dylib" ]; then
    mv "$OVERLAY/ClassicTouchSB.dylib.off" "$OVERLAY/ClassicTouchSB.dylib" 2>/dev/null || true
  fi
}
if [ "$WAS_ACTIVE" = 1 ]; then
  disable_overlay
else
  enable_overlay
fi

chmod 755 /Applications/ClassicTouchReturn.app/ClassicTouchReturn 2>/dev/null || true
rm -f "$D/shell-crashes" "$D/shell-exits" "$D/shell-healthy" "$D/shell-heartbeat" \
      "$D/sleeping"
# Preserve a deliberate Exit-to-Stock/disable flag; only an active shell has
# no reason to keep it.
if [ "$WAS_ACTIVE" = 1 ]; then
  rm -f "$D/disable"
fi
# The dpkg-triggered job reload is intentional; don't count it as a crash.
date +%s > "$D/.restart-requested" 2>/dev/null || true
# Keep the app set matching the mode we are preserving. A fresh install is the
# documented lean set; an inactive (stock) upgrade must restore the stock apps
# instead of stripping them out from under a stock-mode user.
if [ -n "$2" ] && [ "$WAS_ACTIVE" != 1 ]; then
  sh /Library/ClassicTouch/restore-apps-static.sh || true
else
  sh /Library/ClassicTouch/strip-apps-static.sh || true
fi
launchctl unload "$STOCK" 2>/dev/null || true
launchctl load "$STOCK" 2>/dev/null || true
# Load (or refresh) the root supervisor after the shell job so its first
# health window sees the new job on disk.
SUPERVISOR=/Library/LaunchDaemons/com.n4vxn.classictouch-shell-supervisor.plist
launchctl unload "$SUPERVISOR" 2>/dev/null || true
launchctl load "$SUPERVISOR" 2>/dev/null || true
if [ "$WAS_ACTIVE" = 1 ]; then
  echo "ClassicTouch Shell updated; active shell mode preserved."
else
  echo "ClassicTouch Shell installed. Stock SpringBoard remains at $BACKUP."
  echo ""
  echo "ClassicTouch Shell is installed but NOT active yet (safe default)."
  echo "Activate over SSH:  /usr/libexec/classictouch-shell-enable"
  echo "Return to stock:    /usr/libexec/classictouch-shell-disable"
  echo "Details:            /Library/ClassicTouch/README.txt"
fi
exit 0
EOF

cat > "$ROOT/DEBIAN/prerm" <<'EOF'
#!/bin/sh
# Only tear down on real removal, never on an upgrade (dpkg passes "upgrade").
if [ "$1" != "remove" ]; then exit 0; fi
STOCK=/System/Library/LaunchDaemons/com.apple.SpringBoard.plist
BACKUP=/Library/ClassicTouch/SpringBoard.plist.stock
SUPERVISOR=/Library/LaunchDaemons/com.n4vxn.classictouch-shell-supervisor.plist
launchctl unload "$SUPERVISOR" 2>/dev/null || true
if [ -e "$BACKUP" ]; then cp "$BACKUP" "$STOCK"; fi
rm -f /usr/libexec/classictouch-shell /usr/libexec/classictouch-shell-enable /usr/libexec/classictouch-shell-disable /usr/libexec/classictouch-shell-supervisor /usr/libexec/classictouch-shell-switch
sh /Library/ClassicTouch/restore-apps-static.sh || true
if [ -e /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist.off ]; then
  mv /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist.off \
     /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist
fi
if [ -e /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib.off ]; then
  mv /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib.off \
     /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib
fi
launchctl unload "$STOCK" 2>/dev/null || true
launchctl load "$STOCK" 2>/dev/null || true
exit 0
EOF

cat > "$ROOT/DEBIAN/postrm" <<'EOF'
#!/bin/sh
# Do not delete the new package's files during an upgrade.
if [ "$1" != "remove" ] && [ "$1" != "purge" ]; then exit 0; fi
rm -f /Library/ClassicTouch/SpringBoard-shell.plist \
      /Library/ClassicTouch/strip-apps-static.sh \
      /Library/ClassicTouch/restore-apps-static.sh \
      /Library/ClassicTouch/README.txt \
      /Library/ClassicTouch/com.n4vxn.classictouch.default.plist \
      /Library/ClassicTouch/shell \
      /Library/ClassicTouch/SpringBoard.plist.stock \
      /Library/LaunchDaemons/com.n4vxn.classictouch-shell-supervisor.plist
rm -rf /var/mobile/Library/ClassicTouch
exit 0
EOF

chmod 755 "$ROOT/DEBIAN/postinst" "$ROOT/DEBIAN/prerm" "$ROOT/DEBIAN/postrm"

echo 2.0 > work/shell-deb/debian-binary
COPYFILE_DISABLE=1 tar --no-xattrs --uid 0 --gid 0 --uname root --gname wheel \
  -czf work/shell-deb/control.tar.gz -C "$ROOT/DEBIAN" .
COPYFILE_DISABLE=1 tar --no-xattrs --uid 0 --gid 0 --uname root --gname wheel \
  -czf work/shell-deb/data.tar.gz -C "$ROOT" .
rm -f "$DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
( cd work/shell-deb && ar rc "$OLDPWD/$DEB/${PKG}_${VERSION}_iphoneos-arm.deb" \
    debian-binary control.tar.gz data.tar.gz )
echo "built $DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
ar t "$DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
