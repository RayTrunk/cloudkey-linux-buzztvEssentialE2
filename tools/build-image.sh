#!/bin/bash
# Builds the image for a USB stick or microSD card for the BuzzTV Essential E2 from rootfs.tar.
#
# Usage: build-image.sh ROOTFS_TAR OUT_IMG [ROOT_SIZE]
#   ROOT_SIZE   size of the root filesystem, default 2G; cloudkey-firstboot grows it to the medium
# Layout: MBR, partition 1 FAT32 (256 MiB, /boot) with s905_autoscript, Image and the device tree,
# partition 2 ext4 (/). The vendor U-Boot on the eMMC runs s905_autoscript; the image contains no boot loader.
# Needs dosfstools and mtools.
set -euo pipefail
export PATH=/usr/sbin:/sbin:$PATH

TAR=$(realpath "${1:?rootfs.tar is missing}")
OUT=$(realpath -m "${2:?output image is missing}")
SIZE=${3:-2G}
HERE=$(cd "$(dirname "$0")/.." && pwd)
BOOT_START=8192 BOOT_SECTORS=$((256 * 2048))		# sectors
ROOT_START=$((BOOT_START + BOOT_SECTORS))

TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
DISKID=$(od -An -tx4 -N4 /dev/urandom | tr -d ' ')
BOOT=$DISKID-01 ROOT=$DISKID-02
fill() { sed "s/@ROOT_PARTUUID@/$ROOT/g; s/@BOOT_PARTUUID@/$BOOT/g"; }

# --- partition 1: FAT32 with everything the vendor U-Boot loads ---
mkdir "$TMP/x"
tar -xf "$TAR" -C "$TMP/x" --no-same-owner ./boot ./etc/fstab
fill < "$HERE/rootfs/s905_autoscript.txt" > "$TMP/script.txt"
grep -q "root=PARTUUID=$ROOT " "$TMP/script.txt" || { echo "no @ROOT_PARTUUID@ in the boot script" >&2; exit 1; }
python3 "$HERE/tools/mkscript.py" "$TMP/script.txt" "$TMP/x/boot/s905_autoscript"
truncate -s $((BOOT_SECTORS * 512)) "$TMP/boot.fat"
mkfs.vfat -F 32 -n BOOT -h $BOOT_START "$TMP/boot.fat" > /dev/null
mcopy -i "$TMP/boot.fat" "$TMP"/x/boot/* ::
for f in "$TMP"/x/boot/*; do mcopy -i "$TMP/boot.fat" "::${f##*/}" - | cmp - "$f"; done
fsck.vfat -n "$TMP/boot.fat" > /dev/null

# --- partition 2: root filesystem without the files of /boot, fstab with the PARTUUIDs ---
tar --wildcards --delete -f - './boot/*' < "$TAR" > "$TMP/root.tar"
mke2fs -q -t ext4 -O ^orphan_file -L rootfs -d "$TMP/root.tar" "$TMP/root.ext4" "$SIZE"
fill < "$TMP/x/etc/fstab" > "$TMP/fstab"
grep -q "$ROOT" "$TMP/fstab" && grep -q "$BOOT" "$TMP/fstab" || { echo "placeholders missing in fstab" >&2; exit 1; }
debugfs -w "$TMP/root.ext4" -f - > /dev/null <<-END
	cd /etc
	rm fstab
	write $TMP/fstab fstab
	sif fstab uid 0
	sif fstab gid 0
	sif fstab mode 0100644
END
debugfs -R "cat /etc/fstab" "$TMP/root.ext4" 2>/dev/null | cmp -s - "$TMP/fstab" || { echo "writing fstab failed" >&2; exit 1; }
e2fsck -fn "$TMP/root.ext4" > /dev/null

# --- disk ---
ROOT_BYTES=$(stat -c %s "$TMP/root.ext4")
rm -f "$OUT"
truncate -s $((ROOT_START * 512 + ROOT_BYTES)) "$OUT"
sfdisk -q "$OUT" <<-END
	label: dos
	label-id: 0x$DISKID
	start=$BOOT_START, size=$BOOT_SECTORS, type=c, bootable
	start=$ROOT_START, size=$((ROOT_BYTES / 512)), type=83
END
dd if="$TMP/boot.fat" of="$OUT" bs=4M seek=$((BOOT_START * 512)) oflag=seek_bytes conv=notrunc status=none
dd if="$TMP/root.ext4" of="$OUT" bs=4M seek=$((ROOT_START * 512)) oflag=seek_bytes conv=notrunc status=none

sfdisk -d "$OUT"
echo "PARTUUID boot $BOOT root $ROOT"
sha256sum "$OUT"
echo IMAGE-OK
