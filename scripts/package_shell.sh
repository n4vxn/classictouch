#!/bin/bash
# Build the ClassicTouch Shell package. This replaces the SpringBoard job
# with the ClassicTouch app and keeps stock SpringBoard as the recovery path.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/ClassicTouch.app"
[ -x "$APP/ClassicTouch" ] || { echo "run scripts/build_v1.sh first" >&2; exit 1; }

ROOT="build/shell-deb-root"
DEB="build"
VERSION="1.0"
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
# Also ship the standalone app as the "Return to Shell" switcher. It is
# copied to /Applications by postinst only when the ClassicTouch package did
# not already install it, so a shell-only install still has a no-SSH way back
# from stock SpringBoard.
cp -R "$APP" "$ROOT/Library/ClassicTouch/ClassicTouchStandalone.app"
chmod 755 "$ROOT/Library/ClassicTouch/ClassicTouchStandalone.app/ClassicTouch"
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
Description: ClassicTouch Shell - replaces the SpringBoard UI with ClassicTouch and keeps stock SpringBoard as the recovery path. Targets iPod touch 1G on iPhone OS 3.1.3. Installed disabled; run /usr/libexec/classictouch-shell-enable over SSH to activate.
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
mkdir -p /Library/ClassicTouch /var/mobile/Library/ClassicTouch
chown 501:501 /var/mobile/Library/ClassicTouch 2>/dev/null || true
chmod 755 /var/mobile/Library/ClassicTouch
# shell is opt-in: install leaves stock SpringBoard in charge until
# /usr/libexec/classictouch-shell-enable is run over SSH.
touch /Library/ClassicTouch/shell.hold
# The stock SpringBoard recovery path still loads the wallpaper at boot.
if [ -e /Library/ClassicTouchBackup/rootfs/Library/Wallpaper ]; then
  mv /Library/ClassicTouchBackup/rootfs/Library/Wallpaper /Library/
fi
[ -e "$BACKUP" ] || cp "$STOCK" "$BACKUP"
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
# Avoid a second overlay UI when the safe ClassicTouch package is also present.
# Disable both halves of the ClassicTouch overlay so MobileSubstrate cannot inject
# it into the shell process (it caused duplicate ObjC classes and a freeze).
if [ -e /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist ]; then
  mv /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist \
     /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist.off
fi
if [ -e /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib ]; then
  mv /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib \
     /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib.off
fi
# shell-only installs still need a way back from stock SpringBoard without
# SSH. Install the standalone switcher only when ClassicTouch did not.
if [ ! -e /Applications/ClassicTouch.app ] && \
   [ -d /Library/ClassicTouch/ClassicTouchStandalone.app ]; then
  cp -R /Library/ClassicTouch/ClassicTouchStandalone.app /Applications/ClassicTouch.app
  chmod 755 /Applications/ClassicTouch.app/ClassicTouch
  chown -R 0:0 /Applications/ClassicTouch.app 2>/dev/null || true
  : > /Library/ClassicTouch/.standalone-installed-by-shell
fi
rm -f /var/mobile/Library/ClassicTouch/disable \
      /var/mobile/Library/ClassicTouch/shell-crashes \
      /var/mobile/Library/ClassicTouch/shell-exits \
      /var/mobile/Library/ClassicTouch/shell-healthy \
      /var/mobile/Library/ClassicTouch/shell-heartbeat
# The dpkg-triggered job reload is intentional; don't count it as a crash.
date +%s > /var/mobile/Library/ClassicTouch/.restart-requested 2>/dev/null || true
sh /Library/ClassicTouch/strip-apps-static.sh || true
launchctl unload "$STOCK" 2>/dev/null || true
launchctl load "$STOCK" 2>/dev/null || true
# Load (or refresh) the root supervisor after the shell job so its first
# health window sees the new job on disk.
SUPERVISOR=/Library/LaunchDaemons/com.n4vxn.classictouch-shell-supervisor.plist
launchctl unload "$SUPERVISOR" 2>/dev/null || true
launchctl load "$SUPERVISOR" 2>/dev/null || true
echo "ClassicTouch Shell installed. Stock SpringBoard remains at $BACKUP."
echo ""
echo "ClassicTouch Shell is installed but NOT active yet (safe default)."
echo "Activate over SSH:  /usr/libexec/classictouch-shell-enable"
echo "Return to stock:    /usr/libexec/classictouch-shell-disable"
echo "Details:            /Library/ClassicTouch/README.txt"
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
# Remove the switcher only if this package installed it and the real
# ClassicTouch package does not own /Applications/ClassicTouch.app.
if [ -e /Library/ClassicTouch/.standalone-installed-by-shell ]; then
  if ! dpkg -s com.n4vxn.classictouch >/dev/null 2>&1; then
    rm -rf /Applications/ClassicTouch.app
  fi
  rm -f /Library/ClassicTouch/.standalone-installed-by-shell
fi
rm -rf /Library/ClassicTouch/ClassicTouchStandalone.app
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
