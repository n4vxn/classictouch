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
         "$ROOT/Library/ClassicTouch" "$ROOT/var/mobile/Library/Preferences" \
         work/deb

cp -R "$APP" "$ROOT/Applications/"
cp "$DYLIB" "$ROOT/Library/MobileSubstrate/DynamicLibraries/"
cp "$(dirname "$0")/../src/ClassicTouch/App/ClassicTouchSB.plist" \
   "$ROOT/Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist"
mkdir -p "$ROOT/Library/ClassicTouch/Classic"
cp -R Resources/. "$ROOT/Library/ClassicTouch/Classic/"

cat > "$ROOT/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist" <<'PLIST'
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
          "$ROOT/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist"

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
chmod 755 /Applications/ClassicTouch.app/ClassicTouch 2>/dev/null || true
chmod 755 /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib 2>/dev/null || true
chmod -R 755 /Library/ClassicTouch 2>/dev/null || true
# The ClassicTouch Shell app uses the com.apple.springboard bundle id, so the
# overlay dylib must not be active while the shell is installed: MobileSubstrate
# would inject the overlay UI into the shell process (duplicate classes/freeze).
if [ -e /Applications/ClassicTouchShell.app/ClassicTouch ]; then
  mv /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist \
     /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist.off 2>/dev/null || true
  mv /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib \
     /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib.off 2>/dev/null || true
  echo "ClassicTouch Shell detected: overlay kept disabled (standalone app still works)."
else
  echo "ClassicTouch installed. Respring to load the SpringBoard overlay:"
  echo "  killall SpringBoard"
fi
exit 0
EOF
chmod 755 work/deb/postinst

echo 2.0 > work/deb/debian-binary
COPYFILE_DISABLE=1 tar --no-xattrs --uid 0 --gid 0 --uname root --gname wheel \
  -czf work/deb/control.tar.gz -C work/deb control postinst
COPYFILE_DISABLE=1 tar --no-xattrs --uid 0 --gid 0 --uname root --gname wheel \
  -czf work/deb/data.tar.gz -C "$ROOT" .
rm -f "$DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
( cd work/deb && ar rc "$OLDPWD/$DEB/${PKG}_${VERSION}_iphoneos-arm.deb" \
    debian-binary control.tar.gz data.tar.gz )
echo "built $DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
ar t "$DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
