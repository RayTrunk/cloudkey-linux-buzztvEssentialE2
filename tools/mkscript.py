#!/usr/bin/env python3
"""Wrap a U-Boot script as a legacy script image, like `mkimage -A arm64 -O linux -T script -C none`.

Usage: mkscript.py SCRIPT.txt OUTPUT [NAME]
"""
import struct
import sys
import time
import zlib

src, dst = sys.argv[1], sys.argv[2]
name = (sys.argv[3] if len(sys.argv) > 3 else "script").encode()[:31]
script = open(src, "rb").read().replace(b"\r\n", b"\n")
# multi-file payload: length of the only part, 0 terminator, the script itself
data = struct.pack(">II", len(script), 0) + script
IH_OS_LINUX, IH_ARCH_ARM64, IH_TYPE_SCRIPT, IH_COMP_NONE = 5, 22, 6, 0


def header(hcrc):
    return struct.pack(
        ">IIIIIIIBBBB32s",
        0x27051956,  # magic
        hcrc,
        int(time.time()),
        len(data),
        0,  # load address
        0,  # entry point
        zlib.crc32(data) & 0xFFFFFFFF,
        IH_OS_LINUX,
        IH_ARCH_ARM64,
        IH_TYPE_SCRIPT,
        IH_COMP_NONE,
        name.ljust(32, b"\0"),
    )


img = header(zlib.crc32(header(0)) & 0xFFFFFFFF) + data
open(dst, "wb").write(img)
print(f"{dst}: {len(img)} bytes, script {len(script)} bytes")
