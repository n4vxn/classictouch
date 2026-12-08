#!/bin/sh
# Run inside the SSH ramdisk after: /bin/mount.sh
# Re-enables only the ClassicTouch MobileSubstrate overlay.
set -e
ROOT=/mnt1
DATA=/mnt2
DIR="$ROOT/Library/MobileSubstrate/DynamicLibraries"

echo "== enabling ClassicTouch overlay =="

# MobileSubstrate loads a dylib only when a matching .plist filter exists.
if [ -e "$DIR/ClassicTouchSB.plist.disabled" ]; then
    mv "$DIR/ClassicTouchSB.plist.disabled" "$DIR/ClassicTouchSB.plist"
fi
if [ -e "$DIR/ClassicTouchSB.dylib.off" ]; then
    mv "$DIR/ClassicTouchSB.dylib.off" "$DIR/ClassicTouchSB.dylib"
fi

chmod 755 "$DIR/ClassicTouchSB.dylib" 2>/dev/null || true
chmod 644 "$DIR/ClassicTouchSB.plist" 2>/dev/null || true

if [ -x "$DATA/ipcsync" ]; then "$DATA/ipcsync"; fi
echo "== state =="
ls -l "$DIR"/ClassicTouchSB.* 2>/dev/null || true
echo "== ready: run /sbin/reboot_bak =="
