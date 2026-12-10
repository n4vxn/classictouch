#!/bin/bash
# Build ClassicTouch for iPhone OS 3.1.3. Defaults to a fat armv6 + armv7 app.
set -euo pipefail
cd "$(dirname "$0")/.."

SDK="${IPC_SDK:-work/sdk/iPhoneOS3.1.3.sdk}"
SRC="src/ClassicTouch"
SRC_RETURN="src/ClassicTouchReturn"
BUILD="build"
OBJ="$BUILD/obj"
APP="$BUILD/ClassicTouch.app"
ARCHS="${IPC_ARCHS:-armv6 armv7}"

if [ ! -d "$SDK/System/Library/Frameworks/UIKit.framework" ]; then
  echo "error: iPhoneOS 3.1.3 SDK not found at $SDK" >&2
  echo "set IPC_SDK to the SDK path" >&2
  exit 1
fi

rm -rf "$OBJ" "$APP"
mkdir -p "$OBJ" "$APP/Classic"

INCLUDES=(-I"$SRC" -I"$SRC/App" -I"$SRC/Platform" -I"$SRC/Theme"
          -I"$SRC/Media" -I"$SRC/Support" -I"$SRC/Input"
          -I"$SRC/UI/Wheel" -I"$SRC/UI/StatusBar" -I"$SRC/UI/SplitMenu"
          -I"$SRC/UI/CoverFlow" -I"$SRC/UI/NowPlaying")

COMMON=(
  "$SRC/Platform/IPCDeviceProfile.m"
  "$SRC/Platform/IPCHapticDriver.m"
  "$SRC/Theme/IPCThemeManager.m"
  "$SRC/Media/IPCMenuModels.m"
  "$SRC/Theme/IPCClassicTheme.m"
  "$SRC/UI/SplitMenu/IPCClassicView.m"
  "$SRC/UI/StatusBar/IPCBatteryView.m"
  "$SRC/UI/SplitMenu/IPCPreviewArtView.m"
  "$SRC/UI/SplitMenu/IPCBrightnessView.m"
  "$SRC/Support/IPCSettings.m"
  "$SRC/Support/IPCDiagnostics.m"
  "$SRC/UI/Wheel/IPCWheelControlView.m"
  "$SRC/Input/IPCWheelInputController.m"
  "$SRC/Support/IPCFeedback.m"
  "$SRC/Media/IPCMediaLibrary.m"
  "$SRC/Media/IPCMediaPlayerEngine.m"
  "$SRC/Media/IPCAudioController.m"
  "$SRC/UI/CoverFlow/IPCCoverFlowView.m"
  "$SRC/UI/CoverFlow/IPCCoverFlowAlbumView.m"
  "$SRC/UI/NowPlaying/IPCNowPlayingView.m"
  "$SRC/App/IPCMenuBuilder.m"
  "$SRC/App/IPCClassicRootViewController.m"
  "$SRC/App/IPCShellApplication.m"
  "$SRC/Platform/IPCHIDSystem.m"
  "$SRC/Platform/IPCStandbyController.m"
  "$SRC/Platform/IPCShellHost.m"
  "$SRC/Platform/IPCShellHost3.m"
  "$SRC/Platform/IPCShellHost6.m"
  "$SRC/Platform/IPCShellRecovery.m"
)

for ARCH in $ARCHS; do
  ARCH_OBJ="$OBJ/$ARCH"
  mkdir -p "$ARCH_OBJ"
  CFLAGS=(-target "$ARCH-apple-darwin9" -isysroot "$SDK" -miphoneos-version-min=3.1.3
          -fno-objc-arc -fobjc-runtime=macosx-10.5 -O2 -Wall -Wno-deprecated-declarations
          -Wno-unused-parameter "${INCLUDES[@]}")

  echo "== compiling $ARCH"
  OBJS=()
  for f in "${COMMON[@]}"; do
    o="$ARCH_OBJ/$(basename "${f%.m}").o"
    clang "${CFLAGS[@]}" -c "$f" -o "$o"
    OBJS+=("$o")
  done

  APP_OBJS=("${OBJS[@]}")
  for f in "$SRC/App/IPCAppDelegate.m" "$SRC/App/main.m" "$SRC/App/SpringBoard.m"; do
    o="$ARCH_OBJ/$(basename "${f%.m}").o"
    clang "${CFLAGS[@]}" -c "$f" -o "$o"
    APP_OBJS+=("$o")
  done
  clang -target "$ARCH-apple-darwin9" -isysroot "$SDK" -miphoneos-version-min=3.1.3 \
    -o "$BUILD/ClassicTouch-$ARCH" "${APP_OBJS[@]}" \
    -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore \
    -framework MediaPlayer -framework AudioToolbox -framework AVFoundation -framework IOKit \
    -F"$SDK/System/Library/PrivateFrameworks" -framework ImageIO -lSystem

  o="$ARCH_OBJ/IPCTweak.o"
  clang "${CFLAGS[@]}" -c "$SRC/App/IPCTweak.m" -o "$o"
  clang -target "$ARCH-apple-darwin9" -isysroot "$SDK" -miphoneos-version-min=3.1.3 \
    -dynamiclib -install_name /Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib \
    -Wl,-undefined,dynamic_lookup \
    -o "$BUILD/ClassicTouchSB-$ARCH.dylib" "${OBJS[@]}" "$o" \
    -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore \
    -framework MediaPlayer -framework AudioToolbox -framework AVFoundation -framework IOKit \
    -F"$SDK/System/Library/PrivateFrameworks" -framework ImageIO -lSystem
done

APP_SLICES=()
DYLIB_SLICES=()
for ARCH in $ARCHS; do
  APP_SLICES+=("$BUILD/ClassicTouch-$ARCH")
  DYLIB_SLICES+=("$BUILD/ClassicTouchSB-$ARCH.dylib")
done
lipo -create "${APP_SLICES[@]}" -output "$APP/ClassicTouch"
lipo -create "${DYLIB_SLICES[@]}" -output "$BUILD/ClassicTouchSB.dylib"
rm -f "${APP_SLICES[@]}" "${DYLIB_SLICES[@]}"

cp "$SRC/App/Info.plist" "$APP/Info.plist"
# Keep the bundle version in step with the package VERSION so users and logs
# can identify the installed build; dpkg uses the control version.
BUNDLE_VERSION="$(cat VERSION 2>/dev/null || echo 0)"
if command -v plutil >/dev/null 2>&1; then
  plutil -replace CFBundleShortVersionString -string "$BUNDLE_VERSION" "$APP/Info.plist" >/dev/null
  plutil -replace CFBundleVersion -string "$BUNDLE_VERSION" "$APP/Info.plist" >/dev/null
fi
if [ -f Resources/Themes/Silver.ipctheme/app_icon.png ]; then
  sips -z 57 57 Resources/Themes/Silver.ipctheme/app_icon.png --out "$APP/Icon.png" >/dev/null
fi
cp -R Resources/. "$APP/Classic/"

# Tiny return-to-shell app for shell-only installs. It only writes the
# supervisor's request-resume file; the root supervisor performs the switch.
RETURN_APP="$BUILD/ClassicTouchReturn.app"
RETURN_SLICES=()
for ARCH in $ARCHS; do
  ARCH_OBJ="$OBJ/return-$ARCH"
  mkdir -p "$ARCH_OBJ"
  CFLAGS_RETURN=(-target "$ARCH-apple-darwin9" -isysroot "$SDK" -miphoneos-version-min=3.1.3
                 -fno-objc-arc -fobjc-runtime=macosx-10.5 -O2 -Wall -Wno-deprecated-declarations
                 -Wno-unused-parameter -I"$SRC_RETURN")
  RETURN_OBJS=()
  for f in "$SRC_RETURN/main.m" "$SRC_RETURN/IPCReturnAppDelegate.m"; do
    o="$ARCH_OBJ/$(basename "${f%.m}").o"
    clang "${CFLAGS_RETURN[@]}" -c "$f" -o "$o"
    RETURN_OBJS+=("$o")
  done
  clang -target "$ARCH-apple-darwin9" -isysroot "$SDK" -miphoneos-version-min=3.1.3 \
    -o "$BUILD/ClassicTouchReturn-$ARCH" "${RETURN_OBJS[@]}" \
    -framework UIKit -framework Foundation -framework CoreGraphics -lSystem
  RETURN_SLICES+=("$BUILD/ClassicTouchReturn-$ARCH")
done
rm -rf "$RETURN_APP"
mkdir -p "$RETURN_APP"
lipo -create "${RETURN_SLICES[@]}" -output "$RETURN_APP/ClassicTouchReturn"
rm -f "${RETURN_SLICES[@]}"
cp "$SRC_RETURN/Info.plist" "$RETURN_APP/Info.plist"
if command -v plutil >/dev/null 2>&1; then
  plutil -replace CFBundleShortVersionString -string "$BUNDLE_VERSION" "$RETURN_APP/Info.plist" >/dev/null
  plutil -replace CFBundleVersion -string "$BUNDLE_VERSION" "$RETURN_APP/Info.plist" >/dev/null
fi
if [ -f Resources/Themes/Silver.ipctheme/app_icon.png ]; then
  sips -z 57 57 Resources/Themes/Silver.ipctheme/app_icon.png --out "$RETURN_APP/Icon.png" >/dev/null
fi

if command -v ldid >/dev/null 2>&1; then
  echo "== signing with ldid"
  ldid -S"$SRC/App/ClassicTouch.entitlements" "$APP/ClassicTouch" || true
  ldid -S "$BUILD/ClassicTouchSB.dylib" || true
  ldid -S "$RETURN_APP/ClassicTouchReturn" || true
else
  echo "note: ldid not found; binaries are unsigned."
fi

# A build ID is copied along with the app into ClassicTouchShell.app. The
# release checker compares it in both packages so a stale shell build cannot be
# shipped next to a new app build.
BUILD_ID="$(git rev-parse --short HEAD 2>/dev/null || echo unknown)-$(date -u +%Y%m%dT%H%M%SZ)"
if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
  BUILD_ID="$BUILD_ID-dirty"
fi
printf '%s\n' "$BUILD_ID" > "$APP/CTBuildID"
echo "== build id: $BUILD_ID"

echo "== done"
file "$APP/ClassicTouch" "$BUILD/ClassicTouchSB.dylib"
lipo -info "$APP/ClassicTouch"
otool -L "$APP/ClassicTouch" | head -12
