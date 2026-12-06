#!/bin/bash
# Build a .deb containing the app, SpringBoard dylib, shared assets and prefs.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/IPodClassic.app"
DYLIB="build/IPodClassicSB.dylib"
[ -x "$APP/IPodClassic" ] || { echo "run scripts/build_v1.sh first" >&2; exit 1; }
[ -f "$DYLIB" ] || { echo "run scripts/build_v1.sh first" >&2; exit 1; }

ROOT="build/deb-root"
DEB="build"
VERSION="1.0"
PKG="com.ipodclassic.touch"
rm -rf "$ROOT" work/deb
mkdir -p "$ROOT/Applications" "$ROOT/Library/MobileSubstrate/DynamicLibraries" \
         "$ROOT/Library/IPodClassic" "$ROOT/var/mobile/Library/Preferences" \
         work/deb

cp -R "$APP" "$ROOT/Applications/"
cp "$DYLIB" "$ROOT/Library/MobileSubstrate/DynamicLibraries/"
cp "$(dirname "$0")/../src/ClassicPod/App/IPodClassicSB.plist" \
   "$ROOT/Library/MobileSubstrate/DynamicLibraries/IPodClassicSB.plist"
mkdir -p "$ROOT/Library/IPodClassic/Classic"
cp -R Resources/. "$ROOT/Library/IPodClassic/Classic/"

cat > "$ROOT/var/mobile/Library/Preferences/com.ipodclassic.touch.plist" <<'PLIST'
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

chmod -R 755 "$ROOT/Applications/IPodClassic.app/IPodClassic" \
             "$ROOT/Library/MobileSubstrate/DynamicLibraries/IPodClassicSB.dylib"
chmod 644 "$ROOT/Library/MobileSubstrate/DynamicLibraries/IPodClassicSB.plist" \
          "$ROOT/var/mobile/Library/Preferences/com.ipodclassic.touch.plist"

cat > work/deb/control <<EOF
Package: $PKG
Name: iPod Classic UI
Version: $VERSION
Architecture: iphoneos-arm
Description: ClassicPod - native iPod Classic-style UI for iPod touch.
Maintainer: local
Author: local
Section: Tweaks
Depends: mobilesubstrate, firmware (>= 3.0)
EOF

cat > work/deb/postinst <<'EOF'
#!/bin/sh
chmod 755 /Applications/IPodClassic.app/IPodClassic 2>/dev/null || true
chmod 755 /Library/MobileSubstrate/DynamicLibraries/IPodClassicSB.dylib 2>/dev/null || true
chmod -R 755 /Library/IPodClassic 2>/dev/null || true
echo "iPod Classic UI installed. Respring to load the SpringBoard overlay:"
echo "  killall SpringBoard"
exit 0
EOF
chmod 755 work/deb/postinst

echo 2.0 > work/deb/debian-binary
COPYFILE_DISABLE=1 tar --no-xattrs -czf work/deb/control.tar.gz -C work/deb control postinst
COPYFILE_DISABLE=1 tar --no-xattrs -czf work/deb/data.tar.gz -C "$ROOT" .
rm -f "$DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
( cd work/deb && ar rc "$OLDPWD/$DEB/${PKG}_${VERSION}_iphoneos-arm.deb" \
    debian-binary control.tar.gz data.tar.gz )
echo "built $DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
ar t "$DEB/${PKG}_${VERSION}_iphoneos-arm.deb"
