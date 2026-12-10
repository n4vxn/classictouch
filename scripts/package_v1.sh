#!/bin/bash
# Build a .deb containing the app, SpringBoard dylib, shared assets and prefs.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/ClassicTouch.app"
DYLIB="build/ClassicTouchSB.dylib"
[ -x "$APP/ClassicTouch" ] || { echo "run scripts/build_v1.sh first" >&2; exit 1; }
[ -f "$DYLIB" ] || { echo "run scripts/build_v1.sh first" >&2; exit 1; }

ROOT="build/deb-root"
DEB="build"
VERSION="$(cat VERSION)"
PKG="com.n4vxn.classictouch"
rm -rf "$ROOT" work/deb
mkdir -p "$ROOT/Applications" "$ROOT/Library/MobileSubstrate/DynamicLibraries" \
         "$ROOT/Library/ClassicTouch" \
         work/deb

cp -R "$APP" "$ROOT/Applications/"
cp "$DYLIB" "$ROOT/Library/MobileSubstrate/DynamicLibraries/"
cp "$(dirname "$0")/../src/ClassicTouch/App/ClassicTouchSB.plist" \
   "$ROOT/Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist"
mkdir -p "$ROOT/Library/ClassicTouch/Classic"
cp -R Resources/. "$ROOT/Library/ClassicTouch/Classic/"

# Ship this as a template, not as the live preference file. A package-owned
# live file would be overwritten by dpkg on every upgrade and silently reset
# the user's settings; postinst copies it only when no prefs exist yet.
cat > "$ROOT/Library/ClassicTouch/com.n4vxn.classictouch.app-default.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Enabled</key><true/>
    <key>InputMode</key><string>touch</string>
    <key>ClickSound</key><true/>
</dict>
</plist>
PLIST

chmod -R 755 "$ROOT/Applications/ClassicTouch.app/ClassicTouch" \
             "$ROOT/Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib"
chmod 644 "$ROOT/Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist" \
          "$ROOT/Library/ClassicTouch/com.n4vxn.classictouch.app-default.plist"

cat > work/deb/control <<EOF
Package: $PKG
Name: ClassicTouch
Version: $VERSION
Architecture: iphoneos-arm
Description: ClassicTouch - native iPod Classic-style UI for iPod touch 1G on iPhone OS 3.1.3.
Maintainer: n4vxn
Author: n4vxn
Section: Tweaks
Depends: mobilesubstrate, firmware (>= 3.1)
EOF

cat > work/deb/postinst <<'EOF'
#!/bin/sh
# Upgrade-safe: the live preference file is copied from a template only on a
# first install, so future upgrades never reset the user's settings.
PREFS=/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist
DEFAULT=/Library/ClassicTouch/com.n4vxn.classictouch.app-default.plist
OVERLAY=/Library/MobileSubstrate/DynamicLibraries

chmod 755 /Applications/ClassicTouch.app/ClassicTouch 2>/dev/null || true
chmod 755 "$OVERLAY/ClassicTouchSB.dylib" 2>/dev/null || true
chmod -R 755 /Library/ClassicTouch 2>/dev/null || true

SAVE=/Library/ClassicTouch/com.n4vxn.classictouch.prefs-preserved
mkdir -p /Library/ClassicTouch /var/mobile/Library/Preferences
if [ ! -e "$PREFS" ]; then
  # 1.0 shipped the live prefs as a package file. dpkg removes such obsolete
  # files during unpack, so preinst saves a copy and we restore it here.
  if [ -e "$SAVE" ]; then
    cp "$SAVE" "$PREFS" 2>/dev/null || true
  elif [ -e "$DEFAULT" ]; then
    cp "$DEFAULT" "$PREFS" 2>/dev/null || true
  fi
fi
rm -f "$SAVE" 2>/dev/null || true
chown 501:501 "$PREFS" 2>/dev/null || true
chmod 600 "$PREFS" 2>/dev/null || true

# The overlay must be disabled only while ClassicTouch Shell is the process
# that owns the com.apple.springboard bundle id. If the shell package is
# installed but held/disabled, stock SpringBoard is running and the overlay is
# the safe default, so restore it.
shell_active() {
  [ ! -e /Library/ClassicTouch/shell.hold ] &&
  [ ! -e /var/mobile/Library/ClassicTouch/disable ] &&
  grep -q 'classictouch-shell' /System/Library/LaunchDaemons/com.apple.SpringBoard.plist 2>/dev/null
}

if shell_active; then
  if [ -e "$OVERLAY/ClassicTouchSB.plist" ]; then
    mv "$OVERLAY/ClassicTouchSB.plist" "$OVERLAY/ClassicTouchSB.plist.off" 2>/dev/null || true
  fi
  if [ -e "$OVERLAY/ClassicTouchSB.dylib" ]; then
    mv "$OVERLAY/ClassicTouchSB.dylib" "$OVERLAY/ClassicTouchSB.dylib.off" 2>/dev/null || true
  fi
  echo "ClassicTouch Shell is active: overlay kept disabled (standalone app still works)."
else
  if [ -e "$OVERLAY/ClassicTouchSB.plist.off" ] && [ ! -e "$OVERLAY/ClassicTouchSB.plist" ]; then
    mv "$OVERLAY/ClassicTouchSB.plist.off" "$OVERLAY/ClassicTouchSB.plist" 2>/dev/null || true
  fi
  if [ -e "$OVERLAY/ClassicTouchSB.dylib.off" ] && [ ! -e "$OVERLAY/ClassicTouchSB.dylib" ]; then
    mv "$OVERLAY/ClassicTouchSB.dylib.off" "$OVERLAY/ClassicTouchSB.dylib" 2>/dev/null || true
  fi
  echo "ClassicTouch installed. Respring to load the SpringBoard overlay:"
  echo "  killall SpringBoard"
fi
exit 0
EOF
cat > work/deb/preinst <<'EOF'
#!/bin/sh
# Upgrade migration. For 1.0 -> 1.1 the live preference file changes from a
# package-owned file to a user-owned file; dpkg removes files that the old
# package owned but the new one does not. Save the settings before unpack so
# postinst can restore them instead of resetting them.
set -e
PREFS=/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist
SAVE=/Library/ClassicTouch/com.n4vxn.classictouch.prefs-preserved
if [ "$1" = "upgrade" ] && [ -e "$PREFS" ]; then
  mkdir -p /Library/ClassicTouch
  cp "$PREFS" "$SAVE" 2>/dev/null || true
fi
exit 0
EOF

cat > work/deb/postrm <<'EOF'
#!/bin/sh
# Settings in /var are user data: keep them on remove, clear them on purge.
if [ "$1" = "purge" ]; then
  rm -f /var/mobile/Library/Preferences/com.n4vxn.classictouch.plist
fi
# dpkg removes the live overlay paths; the .off names are not in the file list
# (the installer renames them while the shell is active), so clean them here.
rm -f /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist.off \
      /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib.off
rm -f /Library/ClassicTouch/com.n4vxn.classictouch.prefs-preserved
exit 0
EOF

chmod 755 work/deb/postinst work/deb/preinst work/deb/postrm

echo 2.0 > work/deb/debian-binary
COPYFILE_DISABLE=1 tar --no-xattrs --uid 0 --gid 0 --uname root --gname wheel \
  -czf work/deb/control.tar.gz -C work/deb control postinst preinst postrm
COPYFILE_DISABLE=1 tar --no-xattrs --uid 0 --gid 0 --uname root --gname wheel \
  -czf work/deb/data.tar.gz -C "$ROOT" .
rm -f "$DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
( cd work/deb && ar rc "$OLDPWD/$DEB/${PKG}_${VERSION}_iphoneos-arm.deb" \
    debian-binary control.tar.gz data.tar.gz )
echo "built $DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
ar t "$DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
