# Debian 13 with Linux 7.3 for the BuzzTV Essential E2

Plain Debian 13 "trixie" (arm64) with a mainline Linux 7.3 kernel for the BuzzTV Essential E2 (Amlogic
S905X3). It starts from a USB stick or a microSD card and can then be installed on the internal eMMC.
The signed boot loader of the vendor stays in place.

Unofficial project, not affiliated with or endorsed by BuzzTV or Amlogic. **Use at your own risk.**

Tested on one box with 4 GB DDR4, 128 GB eMMC, an RTL8211F gigabit PHY and the Realtek RTL8822CS WiFi and
Bluetooth chip. This is not the BuzzTV E2 or E2 SE, which have other hardware.

## Status

| Feature | Status |
|---|---|
| Start | from a USB stick or the eMMC; about 5 s from the kernel to the login on the eMMC, plus about 7 s in the vendor U-Boot |
| CPU frequency scaling | works, 1000-1908 MHz; 63 °C after 25 s with all 4 cores busy, no throttling (with the heat sink of the box) |
| eMMC | works, HS200 at 200 MHz: about 150 MB/s read, 90 MB/s write |
| USB 3.0 port | works at 5 Gbit/s, a SanDisk stick reads 109 MB/s |
| Ethernet | works, gigabit: 117 MB/s receive, 110 MB/s send |
| HDMI picture | works |
| Sound | works on HDMI and on the AV jack (AUX), each can be switched off, see [Sound](#sound) |
| WiFi | works, connected on 5 GHz (80 MHz, 585 Mbit/s link rate); on 2.4 GHz only the search is tested |
| Bluetooth | works, device search; pairing untested |
| GPU (Mali-G31, `panfrost`) | works with Mesa, up to 800 MHz; not included in the image |
| Video decoder | H.264 and VP9 in hardware, bit-exact, up to 1080p60 tested; see [Video playback](#video-playback). HEVC and MPEG-1/2 untested |
| Power off | stops the system, then the plug must be pulled, see [Power off](#power-off) |
| eMMC installer | works, installed and started from the eMMC on one box |
| IR remote | works with the [TV interface](#tv-interface-optional): NEC, RC-5, RC-6, JVC, Sony, Sanyo and Sharp; new remotes are taught in its settings |
| OTG port (USB 2.0), microSD, LEDs, S/PDIF | untested |
| Kernel updates | `cloudkey-update --file` works on the box; download from a release and rollback tested only in a test directory on a PC |

## Installation

You need a USB stick or microSD card of at least 4 GB and either an HDMI screen with a USB keyboard or a
serial console (115200 baud, header `TX RX 3.3V GND` next to the USB 3.0 port; connect only TX, RX and GND).

1. Download `cloudkey-linux-buzztvessentiale2-*.img.xz` from the
   [releases](https://github.com/RayTrunk/cloudkey-linux-buzztvEssentialE2/releases) and write it to the stick
   or card, e.g. with balenaEtcher or Raspberry Pi Imager. On Linux:

   ```sh
   xzcat cloudkey-linux-buzztvessentiale2-*.img.xz | sudo dd of=/dev/sdX bs=4M conv=fsync
   ```

2. Insert it and connect power. The vendor U-Boot looks for `s905_autoscript` on a microSD card, then on
   USB sticks, and only then on the eMMC, so the system on the eMMC is not changed. The first start grows
   the filesystem to the size of the medium.
3. Log in on the screen or the serial console as `root`, **without a password**. This works only on the
   first login and only on the console, not over SSH. A dialog asks for your user name and password,
   then `root` is locked.
4. Log in with your user (also `ssh USERNAME@IP`, the address is shown after the login) and run
   `sudo cloudkey-config` to set the time zone, WiFi and more, see [Settings](#settings).

After every login an overview shows the kernel, temperature, memory, storage and network addresses.

### TV interface (optional)

[cloudkey-media](https://github.com/RayTrunk/cloudkey-media) turns the box into a TV box with live TV, YouTube, radio,
news and weather. The image already knows the
[package repository](https://github.com/RayTrunk/cloudkey-apt) it comes from:

```sh
sudo apt update
sudo apt install cloudkey-media cloudkey-mpv
sudo apt install --no-install-recommends cog gstreamer1.0-alsa gstreamer1.0-gl \
    gstreamer1.0-plugins-bad gstreamer1.0-plugins-good   # only for YouTube
sudo systemctl enable --now cloudkey-media@$USER   # starts it on the TV, now and at every boot
```

YouTube needs kernel -5 or newer (`uname -r`): older ones show stripes and stop after a seek.

### Installing on the eMMC

> **This erases the two partitions of the eMMC: Android or another Linux on them, with all user files.**

The box has secure boot: it only starts the signed boot loader of the vendor, which is on the eMMC. The
installer of this project therefore never writes outside of the two existing partitions:

| Part of the eMMC | Content | Installer |
|---|---|---|
| Before sector 139264 | vendor boot loader, its environment and data | not changed |
| Partition 1, FAT32, 255 MiB | kernel, device tree, `emmc_autoscript` | formatted and written |
| Between partition 1 and 2 | vendor data | not changed |
| Partition 2, ext4, the rest | Debian | formatted and written |

Start Debian from the stick or card, then:

```sh
sudo cloudkey-install-emmc --check   # only checks, writes nothing
sudo cloudkey-install-emmc           # asks you to type ERASE, then copies the running system
```

It refuses to work unless the partition table is exactly the one above; it does not create one. Before
it writes, it saves the first 1350 MiB of the eMMC (everything up to partition 2) and the boot partitions
boot0 and boot1 to `/root/emmc-backup-*` on the stick, and checks the backup. Partition 2 is not saved.
After copying it compares the copy with the running system, and the area of the boot loader and the
partition table with their state before. **Copy the backup from the stick to a safe place** before you
write a new image to that stick.

Then switch off, pull the plug, remove the stick and connect power again. A stick or card with this
image always has priority over the eMMC, so it is also your emergency system.

## Settings

```sh
sudo cloudkey-config
```

A menu for the device name, password, time zone, time servers and language, a fixed address for the
network cable, WiFi, Bluetooth, the sound output, the eMMC installer and kernel updates. A new fixed
address must be confirmed: without an answer within 3 minutes the previous setting returns.

## Sound

The sound card `EssentialE2` plays the same sound on HDMI and on the AV jack. Choose the outputs:

```sh
sudo cloudkey-audio aux    # only the AV jack
sudo cloudkey-audio hdmi   # only HDMI
sudo cloudkey-audio both   # both
```

The choice is kept in `/etc/cloudkey/audio`; `cloudkey-audio.service` applies it at every start. The
volume of the AV jack is `ACODEC` in `alsamixer`. It starts at 0 % (silent) on a new system, so
`cloudkey-audio` sets it to -10 dB once; after that the volume you choose is kept.

## Power off

`sudo poweroff` stops Debian and shows "Debian has stopped. You can pull the plug now." on the screen
and the serial console. Then pull the plug. A real power off is not possible on this box: the firmware
of the vendor (BL30, part of the signed boot loader) wakes the box up again at once. This also happens
with `systemoff` in the vendor U-Boot, so it is not caused by Linux.

## Updates

`sudo apt update && sudo apt full-upgrade` updates Debian, but **not the kernel**. The kernel is
part of the releases of this project:

```sh
sudo cloudkey-update --check      # is there a newer kernel?
sudo cloudkey-update              # install it, then: sudo reboot
sudo cloudkey-update --rollback   # back to the previous kernel
```

The download is checked against `SHA256SUMS`. The new kernel, device tree and modules are installed next
to the old ones: `/boot/Image.old` and `/boot/meson-sm1-buzztv-essential-e2.dtb.old` stay as the way
back. `/boot` is a FAT partition, so if a new kernel does not start, the files can be renamed on another
computer. `--file DIR` installs `Image`, `meson-sm1-buzztv-essential-e2.dtb` and `modules.tar.gz` from a
local directory.

The `cloudkey-*` commands are updated with `apt`. A box set up with an image from before 2026-12-25 needs the
[package repository](https://github.com/RayTrunk/cloudkey-apt#use-on-a-box) for this.

## WiFi and Bluetooth

The firmware of the RTL8822CS comes from the Debian package `firmware-realtek`.

```sh
sudo cloudkey-wifi   # search for networks and connect
sudo cloudkey-blue   # install bluez, search, pair, connect and remove devices
```

`cloudkey-wifi --status` shows the connection, `--off` deletes it. The network cable has priority as
long as it is plugged in.

## Video playback

The kernel contains the video decoder of
[meson-sm1-codecs](https://github.com/ray38080289/meson-sm1-codecs) (`patches/linux/`) instead of the
`meson_vdec` of the kernel, which hangs with H.264 on this chip. It is a V4L2 mem2mem decoder: ffmpeg and
mpv use it as `h264_v4l2m2m`, `vp9_v4l2m2m` and so on (`hwdec=v4l2m2m-copy` in mpv).

Measured on this box, 20 s of a YouTube video (1200 frames), every frame identical to software decoding:

| Video | CPU time in software (4 threads) | CPU time with the decoder |
|---|---|---|
| H.264 1280x720 60 fps | 18.1 s | 1.0 s |
| H.264 1920x1080 60 fps | 41.6 s | 1.3 s |
| VP9 1280x720 60 fps | 18.1 s | 0.5 s |

In mpv on a 1080p screen the CPU load for H.264 1080p60 drops from 49 % to 8 %. H.264 decoding logs
"VIFIFO usage > VIFIFO size" in the kernel log; the frames are still correct. Only one video can be
decoded at a time: while mpv plays, a second decoder gets no frames.

The firmware for H.264 and VP9 comes from the Debian package `firmware-misc-nonfree`, the one for HEVC and
MPEG-1/2 from [CoreELEC](https://github.com/CoreELEC/media_modules-aml) (`tools/fetch-vdec-firmware.py`,
checked by SHA-256, in `/usr/lib/firmware/updates`).

ffmpeg and mpv: the build of the [X96H project](https://github.com/RayTrunk/cloudkey-linux-x96H)
(`cloudkey-media-arm64.tar.gz`) works here too. Install it as described there, then for example:

```sh
/opt/cloudkey-media/bin/mpv --hwdec=v4l2m2m-copy \
    --ytdl-format="bestvideo[vcodec^=vp09][height<=1080]+bestaudio" "https://www.youtube.com/watch?v=..."
/opt/cloudkey-media/bin/mpv --no-video https://liveradio.swr.de/sw282p3/swr3/play.mp3
```

Run it on the console, not inside a desktop. YouTube needs a current
[yt-dlp](https://github.com/yt-dlp/yt-dlp). Without access to the GPU (`/dev/dri/renderD128`, group
`render`) mpv falls back to software rendering and drops most frames: the user created at the first login
is in this group.

## Fixes compared to other images

- Own device tree: the external gigabit PHY (RTL8211F, `rgmii-txid`) instead of the internal 100 Mbit/s
  PHY, 4 GB of memory (the vendor U-Boot does not fix the memory node), Bluetooth of the RTL8822CS on
  UART A, and the internal DAC with its glue for the AV jack.
- The Meson audio clock controller is a module: built in, the kernel hung at
  "clk: Disabling unused clocks".
- USB OTG controller in dual role mode; in host only mode its driver did not start.
- HDMI and AV sound are switched on after `alsa-restore.service`; a udev rule was too early.
- Video decoder of meson-sm1-codecs in the kernel (see above), with fixes for changes of the picture size, for seeking and
  for pictures that were overwritten while they were still shown (`patches/linux/`).
- Boot logo in the vendor U-Boot, loaded from `/boot/logo.bmp` after the logo of the vendor.
- The eMMC installer keeps the vendor boot loader and its partition layout. Installers of other images
  that write their own U-Boot to the eMMC leave this box unable to start.
- Kernel messages stay off the console (`loglevel=3`), so they do not cover the login.

## Building

Requires Debian 13 (WSL works) with `gcc-aarch64-linux-gnu`, `mmdebstrap`, `qemu-user-static`,
`device-tree-compiler`, `dosfstools`, `mtools` and the usual kernel build packages.

1. **Kernel:** check out Linux `v7.3.6`, then `tools/build-kernel.sh LINUX_TREE BUILD_DIR OUT_DIR`
   (applies `patches/linux/`; configuration: `kernel/config` plus `kernel/debian.config`, device tree:
   `dts/meson-sm1-buzztv-essential-e2.dts`)
2. **Root filesystem:** `rootfs/build.sh OUT_DIR` (optionally with your own `authorized_keys` file); it
   downloads the decoder firmware of CoreELEC, see above. The released images use the shared root filesystem of
   [cloudkey-rootfs](https://github.com/RayTrunk/cloudkey-rootfs) instead, with package repository.
3. **Image:** `tools/build-image.sh rootfs/rootfs.tar IMAGE.img`

No boot loader is built: the box only starts the signed one of the vendor.

`tools/build-rescue.sh LINUX_TREE BUILD_DIR BUSYBOX_ARM64 OUT_DIR` builds a kernel with a busybox shell on
the serial console, which was used to bring up the board; `tools/mkscript.py rootfs/rescue/s905_autoscript.txt
s905_autoscript` makes its boot script. Copy `Image`, the `.dtb` and `s905_autoscript` to a FAT32 stick.
It does not write anything to the eMMC by itself.

## Credits and licenses

Built on [Linux](https://kernel.org) and [Debian](https://www.debian.org). The device tree is based on
the one of the X96 Air in the kernel. The video decoder is from
[meson-sm1-codecs](https://github.com/ray38080289/meson-sm1-codecs), its firmware partly from
[CoreELEC](https://github.com/CoreELEC/media_modules-aml). The `cloudkey-*` programs come from
[UCKG2PLUS](https://github.com/RayTrunk/UCKG2PLUS).

The scripts and documentation in this repository are under the [MIT license](LICENSE). This does not
cover `dts/` (GPL-2.0+ OR MIT, as marked) and `patches/linux/` (GPL-2.0, like the kernel). The kernel, the
Debian packages and the decoder firmware in the images keep their own licenses; the Amlogic firmware is
not part of this repository.
