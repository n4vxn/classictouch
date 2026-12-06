#!/bin/bash
# Sanity checks for a ClassicTouch build.
set -uo pipefail
cd "$(dirname "$0")/.."

ok=0
fail=0
check() { if eval "$2"; then echo "  ok  $1"; ok=$((ok+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }

echo "== binaries"
check "app is fat armv6/armv7" "lipo -info build/ClassicTouch.app/ClassicTouch | grep -q armv7"
check "app links MediaPlayer" "otool -L build/ClassicTouch.app/ClassicTouch | grep -q MediaPlayer"
check "app links UIKit" "otool -L build/ClassicTouch.app/ClassicTouch | grep -q UIKit"
check "app has code signature" "otool -l build/ClassicTouch.app/ClassicTouch | grep -q LC_CODE_SIGNATURE"
check "dylib has code signature" "otool -l build/ClassicTouchSB.dylib | grep -q LC_CODE_SIGNATURE"

echo "== bundle"
check "Info.plist parses" "plutil -lint build/ClassicTouch.app/Info.plist >/dev/null"
check "bundle id" "plutil -extract CFBundleIdentifier raw build/ClassicTouch.app/Info.plist | grep -q com.n4vxn.classictouch"
check "theme present" "[ -f build/ClassicTouch.app/Classic/Themes/Silver.ipctheme/theme.plist ]"
check "theme cover" "[ -f build/ClassicTouch.app/Classic/Themes/Silver.ipctheme/default_album_cover.png ]"
check "haptic sounds" "[ -f build/ClassicTouch.app/Classic/Sounds/wheel_tick.caf ]"

echo
echo "passed: $ok  failed: $fail"
[ "$fail" -eq 0 ]
