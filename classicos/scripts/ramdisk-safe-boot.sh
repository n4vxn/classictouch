#!/bin/sh
# Run inside the Legacy-iOS-Kit SSH ramdisk after:
#   /bin/mount.sh
# It disables the overlay completely and guarantees the stock host can boot.
# No dirname/sync dependency: the ramdisk lacks both.
set -e

ROOT=/mnt1
DATA=/mnt2
DYLIB="$ROOT/Library/MobileSubstrate/DynamicLibraries"

echo "== ClassicOS safe boot =="

# 1. The overlay must not load at all. Rename both halves.
for f in "$DYLIB/ClassicTouchSB.plist" "$DYLIB/ClassicTouchSB.dylib"; do
    if [ -e "$f" ]; then
        mv "$f" "$f.off"
        echo "disabled $f"
    fi
done

# 2. Stock SpringBoard needs /Library/Wallpaper at boot.
if [ ! -e "$ROOT/Library/Wallpaper" ] && \
   [ -e "$ROOT/Library/ClassicOSBackup/rootfs/Library/Wallpaper" ]; then
    mv "$ROOT/Library/ClassicOSBackup/rootfs/Library/Wallpaper" "$ROOT/Library/"
    echo "restored Wallpaper"
fi

# 3. Make sure the SpringBoard job is the stock one.
if [ -e "$ROOT/Library/ClassicTouch/SpringBoard.plist.stock" ]; then
    cp "$ROOT/Library/ClassicTouch/SpringBoard.plist.stock" \
       "$ROOT/System/Library/LaunchDaemons/com.apple.SpringBoard.plist"
    echo "restored stock SpringBoard.plist"
fi

# 4. No Stage 2 opt-in flag may survive.
rm -f "$ROOT/Library/ClassicTouch/stage2.hold"
rm -f "$DATA/mobile/Library/ClassicTouch/disable"
rm -f "$DATA/mobile/Library/ClassicTouch/shell-crashes"

# 5. Flush. ipcsync is copied to /mnt2 by the host wrapper; fall back to the
#    stock reboot binary's own sync if it is missing.
if [ -x "$DATA/ipcsync" ]; then
    "$DATA/ipcsync"
    echo "flushed with ipcsync"
fi

echo "== state =="
ls -l "$DYLIB" 2>/dev/null || true
ls -ld "$ROOT/Library/Wallpaper" 2>/dev/null || echo "WARNING: no wallpaper"
echo "== ready: run reboot_bak =="
