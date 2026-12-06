#!/bin/bash
# Render the Silver theme PNGs from assets/svg. Existing output files are
# overwritten only when a replacement renders successfully; nothing is deleted.
set -u

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SVG_DIR="$ROOT_DIR/assets/svg"
OUT_DIR="$ROOT_DIR/Resources/Themes/Silver.ipctheme"

warn() {
    printf 'warning: %s\n' "$1" >&2
}

if ! mkdir -p "$OUT_DIR"; then
    printf 'error: could not create %s\n' "$OUT_DIR" >&2
    exit 1
fi

find_source() {
    local name="$1"
    local candidate
    for candidate in "$SVG_DIR/$name.svg" "$SVG_DIR/${name}_white.svg"; do
        if [ -f "$candidate" ]; then
            printf '%s' "$candidate"
            return 0
        fi
    done
    return 1
}

render() {
    local name="$1"
    local width="$2"
    local height="$3"
    local suffix="$4"
    local source
    local output="$OUT_DIR/${name}${suffix}.png"

    if ! source="$(find_source "$name")"; then
        warn "missing SVG for $name in $SVG_DIR; skipping"
        return 0
    fi

    if command -v rsvg-convert >/dev/null 2>&1; then
        if ! rsvg-convert -w "$width" -h "$height" -o "$output" "$source" >/dev/null 2>&1; then
            warn "rsvg-convert failed for $name (${width}x${height}); keeping existing output"
            return 0
        fi
    else
        if ! sips -s format png -z "$height" "$width" "$source" --out "$output" >/dev/null 2>&1; then
            warn "sips failed for $name (${width}x${height}); keeping existing output"
            return 0
        fi
    fi

    if [ -f "$output" ]; then
        printf 'rendered %s (%sx%s)\n' "$output" "$width" "$height"
    else
        warn "renderer produced no output for $name (${width}x${height})"
    fi
}

render wheel_deck     320 216 ""
render wheel_deck     640 432 "@2x"
render battery_shell   26  12 ""
render battery_shell   52  24 "@2x"
render icon_shuffle    64  64 ""
render icon_shuffle   128 128 "@2x"
render icon_music_note 64  64 ""
render icon_music_note 128 128 "@2x"
render default_cover  320 320 ""
render default_cover  640 640 "@2x"
render app_icon       512 512 ""
render app_icon      1024 1024 "@2x"
