#!/bin/bash
# Build both ClassicTouch packages from the current tree and verify they carry
# the same compiled app code. On-device tests are still required; see
# docs/RELEASE.md.
set -euo pipefail
cd "$(dirname "$0")/.."

ROOT="$(pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/classictouch-release.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
fail() { echo "error: $*" >&2; exit 1; }

VERSION=$(cat VERSION 2>/dev/null || true)
[ -n "$VERSION" ] || fail "could not read VERSION"
APP_DEB="$ROOT/build/com.n4vxn.classictouch_${VERSION}_iphoneos-arm.deb"
SHELL_DEB="$ROOT/build/com.n4vxn.classictouch.shell_${VERSION}_iphoneos-arm.deb"

if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
    fail "working tree is dirty; commit the release source first"
fi

echo "== build =="
./scripts/build_v1.sh
./scripts/package_v1.sh
./scripts/package_shell.sh
./scripts/verify_v1.sh

extract() {
    local deb="$1" dir="$2"
    mkdir -p "$dir"
    ( cd "$dir" && ar -x "$deb" control.tar.gz data.tar.gz )
    tar -xzf "$dir/control.tar.gz" -C "$dir"
    tar -xzf "$dir/data.tar.gz" -C "$dir"
}

echo "== package metadata =="
extract "$APP_DEB" "$TMP/app"
extract "$SHELL_DEB" "$TMP/shell"

app_name=$(sed -n 's/^Package: //p' "$TMP/app/control" | sed -n '1p')
shell_name=$(sed -n 's/^Package: //p' "$TMP/shell/control" | sed -n '1p')
app_ver=$(sed -n 's/^Version: //p' "$TMP/app/control" | sed -n '1p')
shell_ver=$(sed -n 's/^Version: //p' "$TMP/shell/control" | sed -n '1p')
[ "$app_name" = "com.n4vxn.classictouch" ] || fail "unexpected app package: $app_name"
[ "$shell_name" = "com.n4vxn.classictouch.shell" ] || fail "unexpected shell package: $shell_name"
[ "$app_ver" = "$VERSION" ] || fail "app package version $app_ver != VERSION $VERSION"
[ "$shell_ver" = "$VERSION" ] || fail "shell package version $shell_ver != VERSION $VERSION"
echo "  $app_name $app_ver"
echo "  $shell_name $shell_ver"

echo "== required files =="
for p in \
    "Applications/ClassicTouch.app/ClassicTouch" \
    "Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.dylib" \
    "Library/MobileSubstrate/DynamicLibraries/ClassicTouchSB.plist" \
    "Library/ClassicTouch/Classic"; do
    [ -e "$TMP/app/$p" ] || fail "app package missing $p"
done
for p in \
    "Applications/ClassicTouchShell.app/ClassicTouch" \
    "Applications/ClassicTouchReturn.app/ClassicTouchReturn" \
    "Library/ClassicTouch/SpringBoard-shell.plist" \
    "usr/libexec/classictouch-shell-supervisor"; do
    [ -e "$TMP/shell/$p" ] || fail "shell package missing $p"
done

echo "== upgrade safety =="
# The live preferences file must never be package-owned: dpkg would overwrite
# it on upgrade and reset the user's settings.
if [ -e "$TMP/app/var/mobile/Library/Preferences/com.n4vxn.classictouch.plist" ]; then
    fail "app package ships the live preference file; upgrades would reset settings"
fi
[ -e "$TMP/app/Library/ClassicTouch/com.n4vxn.classictouch.app-default.plist" ] ||
    fail "app package is missing the preference template"
[ -e "$TMP/app/preinst" ] ||
    fail "app package is missing the preinst settings migration"
grep -q 'prefs-preserved' "$TMP/app/preinst" ||
    fail "app preinst does not save settings across the package-owned -> user-owned transition"
grep -q 'prefs-preserved' "$TMP/app/postinst" ||
    fail "app postinst does not restore settings saved by preinst"
# Shell upgrades must preserve the active/stock mode instead of forcing stock.
grep -q 'WAS_ACTIVE' "$TMP/shell/postinst" ||
    fail "shell postinst is not upgrade-aware (missing WAS_ACTIVE)"
# Overlay state must follow the active SpringBoard process on install/upgrade.
grep -q 'shell_active' "$TMP/app/postinst" ||
    fail "app postinst does not keep the overlay state in sync with shell mode"
grep -q 'enable_overlay' "$TMP/shell/postinst" ||
    fail "shell postinst does not restore the overlay when the shell is inactive"
grep -q 'restore-apps-static.sh' "$TMP/shell/postinst" ||
    fail "inactive shell upgrade would strip stock apps from a stock-mode device"
echo "  ok  live prefs not package-owned"
echo "  ok  shell postinst preserves active mode"
echo "  ok  overlay state follows the active shell mode"

echo "== bundle version =="
app_short=$(plutil -p "$TMP/app/Applications/ClassicTouch.app/Info.plist" 2>/dev/null | sed -n 's/.*CFBundleShortVersionString" => "\([^"]*\)".*/\1/p' | sed -n '1p')
shell_short=$(plutil -p "$TMP/shell/Applications/ClassicTouchShell.app/Info.plist" 2>/dev/null | sed -n 's/.*CFBundleShortVersionString" => "\([^"]*\)".*/\1/p' | sed -n '1p')
ret_short=$(plutil -p "$TMP/shell/Applications/ClassicTouchReturn.app/Info.plist" 2>/dev/null | sed -n 's/.*CFBundleShortVersionString" => "\([^"]*\)".*/\1/p' | sed -n '1p')
[ "$app_short" = "$VERSION" ] || fail "app CFBundleShortVersionString $app_short != VERSION $VERSION"
[ "$shell_short" = "$VERSION" ] || fail "shell CFBundleShortVersionString $shell_short != VERSION $VERSION"
[ "$ret_short" = "$VERSION" ] || fail "Return app CFBundleShortVersionString $ret_short != VERSION $VERSION"
echo "  $VERSION (app, shell, return)"

echo "== build id =="
app_build_id=$(cat "$TMP/app/Applications/ClassicTouch.app/CTBuildID" 2>/dev/null || true)
shell_build_id=$(cat "$TMP/shell/Applications/ClassicTouchShell.app/CTBuildID" 2>/dev/null || true)
[ -n "$app_build_id" ] || fail "app package has no CTBuildID"
[ -n "$shell_build_id" ] || fail "shell package has no CTBuildID"
[ "$app_build_id" = "$shell_build_id" ] || fail "build ID mismatch: app $app_build_id, shell $shell_build_id"
echo "  $app_build_id"

echo "== shared compiled code =="
APP_BIN="$TMP/app/Applications/ClassicTouch.app/ClassicTouch"
SHELL_BIN="$TMP/shell/Applications/ClassicTouchShell.app/ClassicTouch"
command -v lipo >/dev/null || fail "lipo is required"
command -v otool >/dev/null || fail "otool is required"
archs=$(lipo -archs "$APP_BIN")
missing=0
for arch in armv6 armv7; do
    case " $archs " in
        *" $arch "*) ;;
        *) echo "  warning: $arch not present in this build"; missing=1; continue ;;
    esac
    lipo -thin "$arch" "$APP_BIN" -output "$TMP/app-$arch"
    lipo -thin "$arch" "$SHELL_BIN" -output "$TMP/shell-$arch"
    ah=$(otool -s __TEXT __text "$TMP/app-$arch" | sed '1,3d' | shasum -a 256 | cut -d' ' -f1)
    sh=$(otool -s __TEXT __text "$TMP/shell-$arch" | sed '1,3d' | shasum -a 256 | cut -d' ' -f1)
    [ "$ah" = "$sh" ] || fail "$arch __TEXT mismatch: shell package is stale"
    echo "  $arch: match"
done
[ "$missing" = 0 ] || fail "release builds must contain armv6 and armv7"

if [ -n "$(git status --porcelain 2>/dev/null)" ]; then
    echo "warning: working tree is not clean; release artifacts do not correspond to a commit"
fi

echo "== artifacts =="
shasum -a 256 "$APP_DEB" "$SHELL_DEB"

cat <<'EOF'

Automated checks passed. On-device tests are still required for BOTH modes:
  1. clean app/overlay install, Cover Flow, exit, uninstall
  2. clean shell install, enable, Cover Flow, power/blank, brightness,
     switch stock/shell, uninstall
See docs/RELEASE.md.
EOF
