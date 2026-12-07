#!/usr/bin/env python3
"""Inject the ClassicOS tweak into SpringBoard without MobileSubstrate."""

import plistlib
import sys


def main():
    if len(sys.argv) != 3:
        raise SystemExit("usage: patch_springboard.py <SpringBoard.plist> <dylib>")

    path, dylib = sys.argv[1:]
    with open(path, "rb") as handle:
        plist = plistlib.load(handle)

    environment = plist.get("EnvironmentVariables") or {}
    environment["DYLD_INSERT_LIBRARIES"] = dylib
    plist["EnvironmentVariables"] = environment

    # Restarting SpringBoard is how ClassicOS exits; a short throttle makes
    # that feel like a respring instead of a black-screen wait.
    plist["ThrottleInterval"] = 1

    with open(path, "wb") as handle:
        plistlib.dump(plist, handle)


if __name__ == "__main__":
    main()
