#!/bin/sh
# Install (or refresh) the ClassicTouch Shell supervisor. Run on the device as
# root, for example:
#
#   sh install-supervisor.sh [/path/to/payload-dir]
#
# The payload directory defaults to ../payload next to this script and must
# contain classictouch-shell-supervisor and com.n4vxn.classictouch-shell-supervisor.plist.
set -e

here=${0%/*}
if [ "$here" = "$0" ]; then
	here=.
fi
SRC=${1:-$here/../payload}

SUP=$SRC/classictouch-shell-supervisor
JOB=$SRC/com.n4vxn.classictouch-shell-supervisor.plist

DEST=/usr/libexec/classictouch-shell-supervisor
JOB_DEST=/Library/LaunchDaemons/com.n4vxn.classictouch-shell-supervisor.plist

DATA=/var/mobile/Library/ClassicTouch
HOLD=/Library/ClassicTouch/shell.hold
STOCK_JOB=/System/Library/LaunchDaemons/com.apple.SpringBoard.plist
STOCK_BAK=/Library/ClassicTouch/SpringBoard.plist.stock

if [ ! -e /usr/libexec ]; then
	echo "install-supervisor: /usr/libexec is missing" >&2
	exit 1
fi
if [ ! -f "$SUP" ]; then
	echo "install-supervisor: missing $SUP" >&2
	exit 1
fi
if [ ! -f "$JOB" ]; then
	echo "install-supervisor: missing $JOB" >&2
	exit 1
fi

mkdir -p /usr/libexec /Library/LaunchDaemons /Library/ClassicTouch "$DATA"

# The shell runs as mobile and writes the health marker, so the state
# directory belongs to mobile. Nothing inside it is user data.
chown 501:501 "$DATA" 2>/dev/null || true
chmod 755 "$DATA" 2>/dev/null || true

# Unload first so a running copy is not rewritten under itself, then install
# the new files atomically.
launchctl unload "$JOB_DEST" 2>/dev/null || true

cp "$SUP" "$DEST.new"
chown 0:0 "$DEST.new"
chmod 755 "$DEST.new"
mv "$DEST.new" "$DEST"

cp "$JOB" "$JOB_DEST.new"
chown 0:0 "$JOB_DEST.new"
chmod 644 "$JOB_DEST.new"
mv "$JOB_DEST.new" "$JOB_DEST"

# Make sure the recovery copy exists, but never overwrite a real backup and
# never save the shell job as if it were stock.
if [ ! -e "$STOCK_BAK" ] && [ -e "$STOCK_JOB" ]; then
	if grep -q 'classictouch-shell' "$STOCK_JOB" 2>/dev/null; then
		echo "WARNING: $STOCK_JOB is the shell job; not saving it as stock" >&2
	else
		cp "$STOCK_JOB" "$STOCK_BAK"
		chmod 644 "$STOCK_BAK"
		echo "saved stock SpringBoard job to $STOCK_BAK"
	fi
fi
if [ ! -e "$STOCK_BAK" ]; then
	echo "WARNING: $STOCK_BAK is missing; the supervisor can only fall back to the disable flag" >&2
fi

# Safe to (re)load mid-session: the boot health window only applies at boot.
date +%s > "$DATA/.restart-requested" 2>/dev/null || true
launchctl load "$JOB_DEST"

echo "ClassicTouch Shell supervisor installed:"
echo "  $DEST"
echo "  $JOB_DEST"
if ! launchctl list | grep -q com.n4vxn.classictouch-shell-supervisor; then
	echo "  (job not listed yet; launchd will start it)"
fi
if [ -e "$HOLD" ]; then
	echo "  note: $HOLD is set, so shell stays off until classictouch-shell-enable"
fi
exit 0
