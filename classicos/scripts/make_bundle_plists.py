#!/usr/bin/env python3
"""Generate the xpwn FirmwareBundle and config plists for iPod1,1 3.1.3.

The bundle format is consumed by Legacy-iOS-Kit's ipsw binary. Keeping this in
Python makes the pipeline independent of the kit's interactive menu and avoids
shipping Apple binaries in the repository.
"""

import hashlib
import json
import os
import plistlib
import sys


def key_entry(keys, image):
    for entry in keys:
        if entry.get("image") == image:
            return entry
    raise SystemExit("missing firmware key: %s" % image)


def main():
    if len(sys.argv) != 5:
        raise SystemExit(
            "usage: make_bundle_plists.py <stock.ipsw> <keys.json> <bundle-dir> <config.plist>"
        )

    stock_ipsw, keys_path, bundle_dir, config_path = sys.argv[1:]
    with open(keys_path) as handle:
        keys = json.load(handle)["keys"]

    rootfs = key_entry(keys, "RootFS")
    ramdisk = key_entry(keys, "RestoreRamdisk")
    kernel = key_entry(keys, "Kernelcache")
    iboot = key_entry(keys, "iBoot")

    with open(stock_ipsw, "rb") as handle:
        digest = hashlib.sha1(handle.read()).hexdigest()

    all_flash = "Firmware/all_flash/all_flash.n45ap.production"
    info = {
        "Filename": os.path.abspath(stock_ipsw),
        "RootFilesystem": rootfs["filename"],
        "RootFilesystemKey": rootfs["key"],
        "RootFilesystemSize": 420,
        "RamdiskOptionsPath": "/usr/local/share/restore/options.plist",
        "SHA1": digest,
        "RamdiskPatches": {
            "asr": {
                "File": "usr/sbin/asr",
                "Patch": "asr.patch",
            }
        },
        "FilesystemPatches": {},
        "FirmwarePatches": {
            "iBSS": {
                "File": "Firmware/dfu/iBSS.n45ap.RELEASE.dfu",
                "Patch": "iBSS.n45ap.RELEASE.patch",
            },
            "Restore Ramdisk": {
                "File": ramdisk["filename"],
                "IV": ramdisk["iv"],
                "Key": ramdisk["key"],
            },
            "KernelCache": {
                "File": kernel["filename"],
                "IV": kernel["iv"],
                "Key": kernel["key"],
                "Patch": "kernelcache.release.patch",
            },
            "iBoot": {
                "File": "%s/%s" % (all_flash, iboot["filename"]),
                "IV": iboot["iv"],
                "Key": iboot["key"],
                "Patch": "iBoot.n45ap.RELEASE.patch",
            },
            "LLB": {
                "File": "%s/LLB.n45ap.RELEASE.img3" % all_flash,
                "Patch": "LLB.n45ap.RELEASE.patch",
            },
            "WTF 2": {
                "File": "Firmware/dfu/WTF.s5l8900xall.RELEASE.dfu",
                "Patch": "WTF.s5l8900xall.RELEASE.patch",
            },
        },
    }

    with open(os.path.join(bundle_dir, "Info.plist"), "wb") as handle:
        plistlib.dump(info, handle)

    config = {
        "FilesystemJailbreak": True,
        "needPref": True,
        "iBootPatches": {
            "debugEnabled": False,
            "bootArgsInjection": False,
            "bootArgsString": "",
        },
    }
    with open(config_path, "wb") as handle:
        plistlib.dump(config, handle)


if __name__ == "__main__":
    main()
