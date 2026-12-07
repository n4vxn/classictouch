#!/bin/bash
# Shared helpers for the ClassicOS IPSW pipeline.

set -euo pipefail

CLASSICOS_LOG_PREFIX="classicos"

log()  { printf '== %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }
die()  { printf 'error: %s\n' "$*" >&2; exit 1; }

require_file() {
    [ -f "$1" ] || die "missing file: $1"
}

require_exec() {
    [ -x "$1" ] || die "missing executable: $1"
}

require_cmd() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

detach_volume() {
    local mnt="$1"
    [ -d "$mnt" ] || return 0
    # The mount table reports /private/var paths on macOS while mktemp often
    # returns /var, so do not try to match the path text. hdiutil is harmless
    # when the volume is already gone.
    hdiutil detach "$mnt" >/dev/null 2>&1 ||
        hdiutil detach -force "$mnt" >/dev/null 2>&1 || true
}

key_field() {
    local json="$1" image="$2" field="$3"
    python3 - "$json" "$image" "$field" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
for entry in data.get("keys", []):
    if entry.get("image") == sys.argv[2]:
        value = entry.get(sys.argv[3])
        if value is not None:
            print(value)
        break
PY
}
