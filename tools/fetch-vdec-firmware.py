#!/usr/bin/env python3
"""Fetch the SM1 video decoder firmware that Debian does not ship (HEVC and MPEG-1/2).

Usage: fetch-vdec-firmware.py DEST_DIR
Writes DEST_DIR/meson/vdec/sm1_hevc_mmu_multi.bin and sm1_mpeg12_multi.bin. They are taken from video_ucode.bin of
CoreELEC media_modules-aml at a fixed commit, the same files as in meson-sm1-codecs (get-firmware.py); every file is
checked against its SHA-256. H.264 and VP9 firmware come from the Debian package firmware-misc-nonfree.
"""
import hashlib
import os
import struct
import sys
import urllib.request

URL = ('https://raw.githubusercontent.com/CoreELEC/media_modules-aml/'
       '201519678d35a9d7bf4dde1f3a328aa9d533589b/firmware/video_ucode.bin')
FILES = {  # file name: (name inside the package, pad to size, sha256)
    'sm1_hevc_mmu_multi.bin': ('sm1_hevc_mmu.bin', 0,
                               '7445147ba943fd9d30d793fbda974acdda4742d465bee06f625ec1033bd018a3'),
    'sm1_mpeg12_multi.bin': ('sm1_mpeg12_multi.bin', 16384,
                             '7c5e437d58d35dbf92ea45740c04406faf4f227ac8b38385fae36360d1605113'),
}


def unpack(buf):
    """name -> firmware of an Amlogic package ('KCAP' header, 256-byte entries)"""
    if buf[256:260] == b'KCAP':
        buf = buf[256:]
    if buf[:4] != b'KCAP':
        sys.exit('video_ucode.bin is not an Amlogic firmware package')
    out, off = {}, 256
    while off + 256 <= len(buf):
        info = buf[off:off + 256]
        length = struct.unpack_from('<i', info, 96)[0]
        if not length:
            break
        fw = buf[off + 256:off + 256 + length]
        out[info[:32].split(b'\0')[0].decode()] = fw[512:512 + struct.unpack_from('<i', fw, 200)[0]]
        off += 256 + length
    return out


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    dest = os.path.join(sys.argv[1], 'meson', 'vdec')
    with urllib.request.urlopen(URL, timeout=60) as r:
        pack = unpack(r.read())
    os.makedirs(dest, exist_ok=True)
    for name, (entry, pad, want) in FILES.items():
        data = pack[entry].ljust(pad, b'\0')
        have = hashlib.sha256(data).hexdigest()
        if have != want:
            sys.exit(f'{name}: sha256 {have}, expected {want}')
        with open(os.path.join(dest, name), 'wb') as f:
            f.write(data)
        print(f'{name}: OK')


if __name__ == '__main__':
    main()
