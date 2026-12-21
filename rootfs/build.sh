#!/bin/bash
# Builds a minimal Debian 13 (trixie) arm64 rootfs for the BuzzTV Essential E2 (Amlogic S905X3).
# Usage: build.sh KERNEL_OUT [authorized_keys]
#   KERNEL_OUT    output of tools/build-kernel.sh: Image-*, meson-sm1-buzztv-essential-e2.dtb, config-*, modules-*.tar.gz
# Result: rootfs.tar. /boot is moved to a FAT partition by the image build, which also replaces @ROOT_PARTUUID@
# and @BOOT_PARTUUID@ in /etc/fstab and in the boot script.
set -euo pipefail
KOUT=$(realpath "${1:?kernel output directory is missing}")
KEYS="${2:+$(realpath "$2")}"
cd "$(dirname "$0")"
DTB=meson-sm1-buzztv-essential-e2.dtb

IMAGE=$(ls "$KOUT"/Image-* | head -n1)
KREL=${IMAGE##*/Image-}
for f in "$KOUT/$DTB" "$KOUT/config-$KREL" "$KOUT/modules-$KREL.tar.gz"; do
	[ -f "$f" ] || { echo "missing: $f" >&2; exit 1; }
done
rm -f rootfs.tar
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
chmod 755 "$TMP"
gunzip -c "$KOUT/modules-$KREL.tar.gz" > "$TMP/modules.tar"	# lib/modules/$KREL/...
mkdir -p "$TMP/boot"
cp "$IMAGE" "$TMP/boot/Image"
cp "$KOUT/$DTB" "$KOUT/config-$KREL" "$TMP/boot/"
# video decoder firmware that Debian does not ship (HEVC, MPEG-1/2); H.264 and VP9 come with firmware-misc-nonfree
mkdir -p "$TMP/fw"
python3 -I ../tools/fetch-vdec-firmware.py "$TMP/fw"

# sync-in keeps the owner and, from a Windows drive, also the mode: set both for the image
OVERLAY_FILES=$(cd overlay && find . -mindepth 1 -printf '/%P ')
HOOKS=(
  --customize-hook="echo essential-e2 > \"\$1/etc/hostname\""
  --customize-hook="printf \"127.0.0.1\tlocalhost\n127.0.1.1\tessential-e2\n\" > \"\$1/etc/hosts\""
  --customize-hook="printf \"PARTUUID=@ROOT_PARTUUID@\t/\text4\tdefaults,noatime\t0\t1\nPARTUUID=@BOOT_PARTUUID@\t/boot\tvfat\tdefaults,noatime,fmask=0022,dmask=0022,nofail\t0\t2\n\" > \"\$1/etc/fstab\""
  --customize-hook="sync-in overlay /"
  # sync-in also gives / the owner and mode of the overlay directory
  --customize-hook="chroot \"\$1\" sh -c 'chown root:root / && chmod 755 /'"
  --customize-hook="chroot \"\$1\" chown -h root:root $OVERLAY_FILES"
  --customize-hook="cd \"\$1\" && for f in $OVERLAY_FILES; do f=.\$f; if [ -d \"\$f\" ] || [ \"\${f#./usr/local/sbin/}\" != \"\$f\" ] || [ \"\${f#./usr/lib/systemd/system-shutdown/}\" != \"\$f\" ] || [ \"\${f#./etc/update-motd.d/}\" != \"\$f\" ]; then chmod 755 \"\$f\"; else chmod 644 \"\$f\"; fi; done"
  # login overview: 20-cloudkey-sysinfo shows the kernel, so no uname line and no long text from Debian
  --customize-hook="rm -f \"\$1/etc/update-motd.d/10-uname\" && : > \"\$1/etc/motd\""
  --customize-hook="sync-in $TMP/boot /boot"
  --customize-hook="mkdir -p \"\$1/usr/lib/firmware/updates\""
  --customize-hook="sync-in $TMP/fw /usr/lib/firmware/updates"
  --customize-hook="chroot \"\$1\" chown -R root:root /usr/lib/firmware/updates"
  --customize-hook="chroot \"\$1\" chown -R root:root /boot"
  --customize-hook="tar-in $TMP/modules.tar /usr"
  # tar-in keeps the owners of the archives, also of /usr/lib
  --customize-hook="chroot \"\$1\" sh -c 'chown root:root /usr/lib && chmod 755 /usr/lib && chown -R root:root /usr/lib/modules'"
  --customize-hook="chroot \"\$1\" depmod -a $KREL"
  # our kernel only knows the upstream signature of the WiFi regulatory database, not the one of Debian
  --customize-hook="chroot \"\$1\" update-alternatives --set regulatory.db /lib/firmware/regulatory.db-upstream"
  --customize-hook="rm -f \"\$1\"/etc/ssh/ssh_host_*"
  # root has no password, but only for the first login on the console: cloudkey-setup creates the user and locks root
  --customize-hook="chroot \"\$1\" passwd -d root"
  --customize-hook="touch \"\$1/etc/cloudkey-firstboot\" \"\$1/etc/cloudkey-setup\""
  --customize-hook="chroot \"\$1\" systemctl enable systemd-networkd systemd-resolved systemd-timesyncd ssh cloudkey-firstboot cloudkey-audio"
  --customize-hook="ln -sf /run/systemd/resolve/stub-resolv.conf \"\$1/etc/resolv.conf\""
)
if [ -n "$KEYS" ]; then
  HOOKS+=(--customize-hook="mkdir -p -m 700 \"\$1/root/.ssh\"" --customize-hook="upload $KEYS /root/.ssh/authorized_keys" --customize-hook="chmod 600 \"\$1/root/.ssh/authorized_keys\"")
fi
mmdebstrap --mode=unshare --arch=arm64 --variant=minbase \
  --include=systemd-sysv,udev,dbus,systemd-resolved,systemd-timesyncd,openssh-server,iproute2,iputils-ping,kmod,ca-certificates,curl,nano,less,procps,e2fsprogs,util-linux,fdisk,sudo,apt-utils,wireless-regdb,linux-sysctl-defaults,iw,wpasupplicant,whiptail,cloud-guest-utils,device-tree-compiler,ethtool,alsa-utils,dosfstools,firmware-realtek,firmware-misc-nonfree \
  "${HOOKS[@]}" \
  trixie rootfs.tar \
  "deb http://deb.debian.org/debian trixie main non-free-firmware" \
  "deb http://deb.debian.org/debian trixie-updates main non-free-firmware" \
  "deb http://security.debian.org/debian-security trixie-security main non-free-firmware"
ls -la rootfs.tar
echo "kernel $KREL"
echo BUILD-OK
