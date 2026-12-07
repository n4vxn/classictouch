#!/bin/bash
# Verify a staged ClassicOS root filesystem or a finished ClassicOS IPSW.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib.sh"

TARGET="${1:-$ROOT/build/classicos/iPod1,1_3.1.3_7E18_ClassicOS.ipsw}"
KEYS="$HERE/../keys/iPod1,1_7E18.json"
MANIFESTS="$HERE/../manifests"
ROOTFS_NAME="$(key_field "$KEYS" RootFS filename)"

ok=0
fail=0
pass() { printf '  ok   %s\n' "$1"; ok=$((ok + 1)); }
bad()  { printf '  FAIL %s\n' "$1"; fail=$((fail + 1)); }

check_file() {
    if [ -f "$2" ]; then pass "$1"; else bad "$1"; fi
}
check_exec() {
    if [ -x "$2" ]; then pass "$1"; else bad "$1"; fi
}
check_exists() {
    if [ -e "$2" ]; then pass "$1"; else bad "$1"; fi
}
check_absent() {
    if [ ! -e "$2" ]; then pass "$1"; else bad "$1"; fi
}
check_zip_entry() {
    local names
    names="$(zipinfo -1 "$2" 2>/dev/null)"
    if grep -Fxq "$3" <<<"$names"; then pass "$1"; else bad "$1"; fi
}

TMP="$(mktemp -d "${TMPDIR:-/tmp}/classicos-verify.XXXXXX")"
TMP="$(cd "$TMP" && pwd -P)"
MNT="$TMP/mnt"
mkdir -p "$MNT"
cleanup() {
    detach_volume "$MNT"
    rm -rf "$TMP"
}
trap cleanup EXIT

if [ -d "$TARGET" ]; then
    ROOTDIR="$TARGET"
else
    require_file "$TARGET"
    require_cmd zipinfo
    require_cmd unzip
    require_cmd python3
    log "checking IPSW structure"
    check_zip_entry "root filesystem in IPSW" "$TARGET" "$ROOTFS_NAME"
    check_zip_entry "iBSS in IPSW" "$TARGET" "Firmware/dfu/iBSS.n45ap.RELEASE.dfu"
    check_zip_entry "iBoot in IPSW" "$TARGET" "Firmware/all_flash/all_flash.n45ap.production/iBoot.n45ap.RELEASE.img3"
    check_zip_entry "LLB in IPSW" "$TARGET" "Firmware/all_flash/all_flash.n45ap.production/LLB.n45ap.RELEASE.img3"
    check_zip_entry "kernelcache in IPSW" "$TARGET" "kernelcache.release.s5l8900x"

    unzip -o -q "$TARGET" "$ROOTFS_NAME" Restore.plist -d "$TMP" || die "cannot extract IPSW"
    if [ "$(head -c 8 "$TMP/$ROOTFS_NAME" 2>/dev/null)" = "encrcdsa" ]; then
        bad "root filesystem is unencrypted"
    else
        pass "root filesystem is unencrypted"
    fi
    if python3 -c "import plistlib,sys; p=plistlib.load(open(sys.argv[1],'rb')); sys.exit(0 if p.get('ProductType')=='iPod1,1' and p.get('ProductVersion')=='3.1.3' else 1)" "$TMP/Restore.plist"; then
        pass "Restore.plist is iPod1,1 3.1.3"
    else
        bad "Restore.plist is iPod1,1 3.1.3"
    fi

    log "mounting root filesystem"
    hdiutil attach -readonly -nobrowse -mountpoint "$MNT" "$TMP/$ROOTFS_NAME" >/dev/null ||
        die "could not mount $TMP/$ROOTFS_NAME"
    ROOTDIR="$MNT"
fi

log "checking required files"
while IFS= read -r path; do
    case "$path" in ''|'#'*) continue;; esac
    check_exists "kept $path" "$ROOTDIR$path"
done < "$MANIFESTS/keep.txt"

log "checking stripped applications"
while IFS= read -r name; do
    case "$name" in ''|'#'*) continue;; esac
    check_absent "removed $name" "$ROOTDIR/Applications/$name"
done < "$MANIFESTS/strip-apps.txt"

log "checking stripped daemons"
while IFS= read -r name; do
    case "$name" in ''|'#'*) continue;; esac
    check_absent "removed $name" "$ROOTDIR/System/Library/LaunchDaemons/$name"
done < "$MANIFESTS/strip-daemons.txt"

log "checking ClassicOS injection"
check_exec "ClassicTouch executable" "$ROOTDIR/Applications/ClassicTouch.app/ClassicTouch"
check_exec "SpringBoard dylib" "$ROOTDIR/Library/ClassicTouch/ClassicTouchSB.dylib"
check_file "ClassicOS marker" "$ROOTDIR/Library/ClassicTouch/classicos"
check_file "theme assets" "$ROOTDIR/Applications/ClassicTouch.app/Classic/Themes/Silver.ipctheme/theme.plist"
check_file "haptic sounds" "$ROOTDIR/Applications/ClassicTouch.app/Classic/Sounds/wheel_tick.caf"
check_absent "no MobileSubstrate dependency" "$ROOTDIR/Library/MobileSubstrate"
check_absent "no old app bundle" "$ROOTDIR/Applications/IPodClassic.app"

if grep -q '^/dev/disk0s1 / hfs rw' "$ROOTDIR/private/etc/fstab"; then
    pass "root filesystem is rw"
else
    bad "root filesystem is rw"
fi

if python3 -c "import plistlib,sys; p=plistlib.load(open(sys.argv[1],'rb')); sys.exit(0 if p.get('EnvironmentVariables',{}).get('DYLD_INSERT_LIBRARIES')==sys.argv[2] else 1)" \
    "$ROOTDIR/System/Library/LaunchDaemons/com.apple.SpringBoard.plist" \
    "/Library/ClassicTouch/ClassicTouchSB.dylib"; then
    pass "SpringBoard loads the dylib"
else
    bad "SpringBoard loads the dylib"
fi

if python3 -c "import plistlib,sys; p=plistlib.load(open(sys.argv[1],'rb')); sys.exit(0 if p.get('Enabled') is True else 1)" \
    "$ROOTDIR/private/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist"; then
    pass "tweak preferences enabled"
else
    bad "tweak preferences enabled"
fi

echo
printf 'passed: %d  failed: %d\n' "$ok" "$fail"
[ "$fail" -eq 0 ]
