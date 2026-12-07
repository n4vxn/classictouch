#!/bin/bash
# Restore a ClassicOS IPSW to an iPod touch 1G with the USB workaround that
# avoids the "Failed to place device in restore mode" failure.
#
# Run as root so usbd can be paused:
#   sudo -E ./classicos/scripts/restore_classicos.sh
set -euo pipefail

if [ "$(id -u)" != "0" ]; then
    echo "run with: sudo -E $0" >&2
    exit 1
fi

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
KIT="${LEGACY_KIT:-$ROOT/work/Legacy-iOS-Kit}"
IPSW="${CLASSICOS_IPSW:-$ROOT/build/classicos/iPod1,1_3.1.3_7E18_ClassicOS.ipsw}"
WORK="${CLASSICOS_RESTORE_WORK:-$ROOT/build/classicos/restore-work}"
IRE="$KIT/bin/macos/irecovery"
IDR="$KIT/bin/macos/idevicerestore"
WTF="$KIT/saved/WTF.s5l8900xall.RELEASE.dfu.patched"

[ -x "$IRE" ] || { echo "missing $IRE" >&2; exit 1; }
[ -x "$IDR" ] || { echo "missing $IDR" >&2; exit 1; }
[ -f "$IPSW" ] || { echo "missing $IPSW" >&2; exit 1; }
[ -f "$WTF" ] || { echo "missing $WTF; run the kit once so it downloads and patches WTF" >&2; exit 1; }

mkdir -p "$WORK"
unzip -o -q "$IPSW" "Firmware/dfu/iBSS.n45ap.RELEASE.dfu" -d "$WORK"
IBSS="$WORK/Firmware/dfu/iBSS.n45ap.RELEASE.dfu"
[ -f "$IBSS" ] || { echo "missing iBSS in $IPSW" >&2; exit 1; }

USBD_STOPPED=0
resume_usbd() {
    if [ "$USBD_STOPPED" = "1" ]; then
        killall -CONT -c usbd >/dev/null 2>&1 || true
    fi
}
trap resume_usbd EXIT

mode() { "$IRE" -q 2>/dev/null | awk '/^MODE:/ {print $2}'; }
srtg() { "$IRE" -q 2>/dev/null | awk '/^SRTG:/ {print $2}'; }

wait_for_dfu_after_restart() {
    echo "Force restart the iPod now: hold Power+Home for about 15 seconds."
    echo "Waiting for the device to disappear..."
    for _ in $(seq 1 60); do
        [ -z "$(mode)" ] && break
        sleep 1
    done
    echo "Now enter DFU: hold Power+Home for 10 seconds, release Power, keep Home for 8-10 seconds."
    echo "Waiting for DFU..."
    for _ in $(seq 1 120); do
        [ "$(mode)" = "DFU" ] && return 0
        sleep 1
    done
    return 1
}

send_wtf() {
    echo "== sending patched WTF (usbd running)"
    "$IRE" -f "$WTF" >/dev/null
    for _ in $(seq 1 20); do
        [ "$(srtg)" = "iBoot-636.66.3x" ] && return 0
        sleep 1
    done
    return 1
}

echo "== device mode: $(mode), iBoot: $(srtg)"

if [ "$(mode)" = "DFU" ] && [ "$(srtg)" != "iBoot-636.66.3x" ]; then
    if ! send_wtf; then
        echo "WTF did not take in the current DFU state." >&2
        if ! wait_for_dfu_after_restart; then
            echo "No fresh DFU device found." >&2
            exit 1
        fi
        if ! send_wtf; then
            echo "WTF did not take after a fresh DFU entry." >&2
            exit 1
        fi
    fi
fi

if [ "$(mode)" = "DFU" ]; then
    echo "== sending iBSS"
    "$IRE" -f "$IBSS" >/dev/null
    for _ in $(seq 1 20); do
        [ "$(mode)" = "Recovery" ] && break
        sleep 1
    done
fi

if [ "$(mode)" != "Recovery" ]; then
    echo "device is not in Recovery mode (mode=$(mode))." >&2
    echo "Force restart the iPod, re-enter DFU, then run this again." >&2
    exit 1
fi

echo "== stopping usbd for idevicerestore"
if killall -STOP -c usbd >/dev/null 2>&1; then
    USBD_STOPPED=1
fi
export USB_PACKET_SIZE=64

if [ "${CLASSICOS_IDR_EXACT:-0}" = "1" ]; then
    echo "== running idevicerestore (exact -e -c)"
    "$IDR" -e -c "$IPSW"
else
    echo "== running idevicerestore"
    IDR_ARGS="${CLASSICOS_IDR_ARGS:-}"
    # shellcheck disable=SC2086
    "$IDR" $IDR_ARGS -e -d -w -c -y --cache-path "$WORK" "$IPSW"
fi

echo "== restore finished"
