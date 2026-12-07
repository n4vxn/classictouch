#!/bin/bash
# Build a stripped, ClassicOS-branded iPhone OS 3.1.3 IPSW for iPod touch 1G.
#
# The pipeline is intentionally split in two: Legacy-iOS-Kit's xpwn ipsw tool
# produces the patched boot chain and an unencrypted, expanded root filesystem;
# this script then stages that root filesystem and repacks the IPSW.
set -euo pipefail
export COPYFILE_DISABLE=1

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
. "$HERE/lib.sh"

DEVICE="iPod1,1"
VERSION="3.1.3"
BUILD="7E18"

STOCK="${IPC_STOCK_IPSW:-$ROOT/work/touch313/${DEVICE}_${VERSION}_${BUILD}_Restore.ipsw}"
KIT="${LEGACY_KIT:-$ROOT/work/Legacy-iOS-Kit}"
WORK="${CLASSICOS_WORK:-$ROOT/build/classicos/work}"
OUT="${CLASSICOS_OUT:-$ROOT/build/classicos/${DEVICE}_${VERSION}_${BUILD}_ClassicOS.ipsw}"
APP="${CLASSICOS_APP:-$ROOT/build/ClassicTouch.app}"
DYLIB="${CLASSICOS_DYLIB:-$ROOT/build/ClassicTouchSB.dylib}"
SIZE_ADD="${CLASSICOS_ROOTFS_SIZE_ADD:-500}"
KEYS="$HERE/../keys/${DEVICE}_${BUILD}.json"
PATCHES="$HERE/../patches/${DEVICE}_${VERSION}_${BUILD}"
MANIFESTS="$HERE/../manifests"
PAYLOAD="$HERE/../payload"

require_cmd unzip
require_cmd zip
require_cmd zipinfo
require_cmd hdiutil
require_cmd python3
require_file "$STOCK"
require_exec "$KIT/bin/macos/ipsw"
require_file "$KEYS"
[ -d "$PATCHES" ] || die "missing patch directory: $PATCHES"

if [ "${CLASSICOS_SKIP_APP:-0}" != "1" ]; then
    log "building ClassicTouch app and SpringBoard dylib"
    "$ROOT/scripts/build_v1.sh"
fi
[ -d "$APP" ] || die "missing app bundle: $APP"
[ -f "$DYLIB" ] || die "missing dylib: $DYLIB"

ROOTFS_NAME="$(key_field "$KEYS" RootFS filename)"
[ -n "$ROOTFS_NAME" ] || die "could not read RootFS filename from $KEYS"

rm -rf "$WORK"
mkdir -p "$WORK/base/FirmwareBundles"

BUNDLE="$WORK/base/FirmwareBundles/Down_${DEVICE}_${VERSION}_${BUILD}.bundle"
mkdir -p "$BUNDLE"
cp "$PATCHES"/*.patch "$BUNDLE/"

log "extracting all_flash manifest from stock IPSW"
unzip -o -q "$STOCK" "Firmware/all_flash/all_flash.n45ap.production/manifest" -d "$WORK/base"
mv "$WORK/base/Firmware/all_flash/all_flash.n45ap.production/manifest" "$BUNDLE/manifest"

log "generating xpwn bundle plists"
python3 "$HERE/make_bundle_plists.py" \
    "$STOCK" "$KEYS" "$BUNDLE" "$WORK/base/FirmwareBundles/config.plist"

BASE_IPSW="${CLASSICOS_BASE_IPSW:-}"
if [ -n "$BASE_IPSW" ]; then
    log "using existing base IPSW: $BASE_IPSW"
    require_file "$BASE_IPSW"
else
    log "patching boot chain and expanding the system partition (+${SIZE_ADD} MB)"
    ( cd "$WORK/base" && "$KIT/bin/macos/ipsw" "$STOCK" base.ipsw \
        -S "$SIZE_ADD" -ramdiskgrow 10 )
    BASE_IPSW="$WORK/base/base.ipsw"
fi
[ -f "$BASE_IPSW" ] || die "xpwn did not produce $BASE_IPSW"

log "extracting unencrypted root filesystem"
unzip -o -q "$BASE_IPSW" "$ROOTFS_NAME" -d "$WORK"
BASE_ROOTFS="$WORK/$ROOTFS_NAME"
[ -f "$BASE_ROOTFS" ] || die "missing root filesystem in base IPSW"

RW="$WORK/rootfs-rw.dmg"
rm -f "$RW"
hdiutil convert "$BASE_ROOTFS" -format UDRW -o "$RW" >/dev/null

MNT="$WORK/mnt"
mkdir -p "$MNT"
log "mounting staged root filesystem"
hdiutil attach -nobrowse -mountpoint "$MNT" "$RW" >/dev/null ||
    die "could not mount $RW"
cleanup() {
    detach_volume "$MNT"
    if [ "${CLASSICOS_CLEAN:-0}" = "1" ]; then
        rm -rf "$WORK"
    fi
}
trap cleanup EXIT

log "applying strip lists"
while IFS= read -r name; do
    case "$name" in ''|'#'*) continue;; esac
    rm -rf "$MNT/Applications/$name"
done < "$MANIFESTS/strip-apps.txt"

while IFS= read -r name; do
    case "$name" in ''|'#'*) continue;; esac
    rm -f "$MNT/System/Library/LaunchDaemons/$name"
done < "$MANIFESTS/strip-daemons.txt"

while IFS= read -r path; do
    case "$path" in ''|'#'*) continue;; esac
    rm -rf "$MNT$path"
done < "$MANIFESTS/strip-paths.txt"

while IFS= read -r bundle; do
    case "$bundle" in ''|'#'*) continue;; esac
    [ -d "$MNT$bundle" ] || continue
    find "$MNT$bundle" -name '*.lproj' -type d | while IFS= read -r loc; do
        case "$(basename "$loc")" in
            en.lproj|English.lproj|Base.lproj) ;;
            *) rm -rf "$loc" ;;
        esac
    done
done < "$MANIFESTS/strip-locales.txt"

log "injecting ClassicTouch app, tweak and preferences"
rm -rf "$MNT/Applications/ClassicTouch.app"
cp -R "$APP" "$MNT/Applications/"
mkdir -p "$MNT/Library/ClassicTouch"
cp "$DYLIB" "$MNT/Library/ClassicTouch/ClassicTouchSB.dylib"
chmod 755 "$MNT/Applications/ClassicTouch.app/ClassicTouch" \
          "$MNT/Library/ClassicTouch/ClassicTouchSB.dylib"
touch "$MNT/Library/ClassicTouch/classicos"

mkdir -p "$MNT/private/var/mobile/Library/Preferences"
cp "$PAYLOAD/com.n4vxn.classictouch.plist" \
   "$MNT/private/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist"
chmod 644 "$MNT/private/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist"

log "making the root filesystem writable"
cp "$PAYLOAD/fstab" "$MNT/private/etc/fstab"
chmod 644 "$MNT/private/etc/fstab"

log "injecting the tweak into SpringBoard's launchd job"
python3 "$HERE/patch_springboard.py" \
    "$MNT/System/Library/LaunchDaemons/com.apple.SpringBoard.plist" \
    "/Library/ClassicTouch/ClassicTouchSB.dylib"

detach_volume "$MNT"
trap - EXIT

log "rebuilding compressed root filesystem"
NEW_ROOTFS="$WORK/$ROOTFS_NAME"
rm -f "$NEW_ROOTFS"
hdiutil convert "$RW" -format UDZO -o "$NEW_ROOTFS" >/dev/null

log "repacking $OUT"
rm -f "$OUT"
cp "$BASE_IPSW" "$OUT"
zip -d "$OUT" "$ROOTFS_NAME" >/dev/null 2>&1 || true
if grep -Fxq "$ROOTFS_NAME" <<<"$(zipinfo -1 "$OUT" 2>/dev/null)"; then
    die "could not remove the old root filesystem from $OUT"
fi
( cd "$WORK" && zip -r0X "$OUT" "$ROOTFS_NAME" >/dev/null )

if [ "${CLASSICOS_VERIFY:-1}" != "0" ]; then
    "$HERE/verify_classicos.sh" "$OUT"
fi

if [ "${CLASSICOS_CLEAN:-0}" = "1" ]; then
    rm -rf "$WORK"
fi

log "built $OUT"
log "flash with Legacy-iOS-Kit: Restore/Downgrade -> Other (Custom IPSW)"
