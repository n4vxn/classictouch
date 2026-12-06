#!/bin/bash
# Sanity checks for a ClassicPod build.
set -uo pipefail
cd "$(dirname "$0")/.."

ok=0
fail=0
check() { if eval "$2"; then echo "  ok  $1"; ok=$((ok+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }

echo "== binaries"
check "app is fat armv6/armv7" "lipo -info build/IPodClassic.app/IPodClassic | grep -q armv7"
check "app links MediaPlayer" "otool -L build/IPodClassic.app/IPodClassic | grep -q MediaPlayer"
check "app links UIKit" "otool -L build/IPodClassic.app/IPodClassic | grep -q UIKit"
check "app has code signature" "otool -l build/IPodClassic.app/IPodClassic | grep -q LC_CODE_SIGNATURE"
check "dylib has code signature" "otool -l build/IPodClassicSB.dylib | grep -q LC_CODE_SIGNATURE"

echo "== bundle"
check "Info.plist parses" "plutil -lint build/IPodClassic.app/Info.plist >/dev/null"
check "bundle id" "plutil -extract CFBundleIdentifier raw build/IPodClassic.app/Info.plist | grep -q com.ipodclassic.touch"
check "theme present" "[ -f build/IPodClassic.app/Classic/Themes/Silver.ipctheme/theme.plist ]"
check "theme cover" "[ -f build/IPodClassic.app/Classic/Themes/Silver.ipctheme/default_album_cover.png ]"
check "haptic sounds" "[ -f build/IPodClassic.app/Classic/Sounds/wheel_tick.caf ]"

echo
echo "passed: $ok  failed: $fail"
[ "$fail" -eq 0 ]
