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

APP_VERSION=$(sed -n 's/^VERSION="\(.*\)"/\1/p' scripts/package_v1.sh | sed -n '1p')
SHELL_VERSION=$(sed -n 's/^VERSION="\(.*\)"/\1/p' scripts/package_shell.sh | sed -n '1p')
[ -n "$APP_VERSION" ] || fail "could not read app VERSION"
[ -n "$SHELL_VERSION" ] || fail "could not read shell VERSION"
[ "$APP_VERSION" = "$SHELL_VERSION" ] || fail "source versions differ: app $APP_VERSION, shell $SHELL_VERSION"
APP_DEB="$ROOT/build/com.n4vxn.classictouch_${APP_VERSION}_iphoneos-arm.deb"
SHELL_DEB="$ROOT/build/com.n4vxn.classictouch.shell_${SHELL_VERSION}_iphoneos-arm.deb"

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
[ "$app_ver" = "$shell_ver" ] || fail "version mismatch: app $app_ver, shell $shell_ver"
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
