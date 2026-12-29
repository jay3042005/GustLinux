# Boot images

The [Debian release](https://github.com/jay3042005/GustLinux/releases/tag/debian-13-test2) contains the boot image that runs on the development phone; its start files are in [`release/`](release/). Use that one.

## Separate developer image

The rest of this page is about an experimental image from the kernel prerelease. It does **not** fit the modules in the Debian release.

`boot.img` is a flashable Android v2 **boot partition only** image for one configuration: POCO C65 `gust` / `c3upg`, unlocked, slot A, 2048-byte pages and the reference bootloader DTB table. It has not been boot-tested. It does **not** install a system, run Android apps, or supply a root filesystem. Do not use it on a stock phone, a broken custom ROM, another slot, or a different boot layout. A wrong DTB can break Fastboot itself. Keep your original boot partition backup off-device.

### Before flashing

1. Follow the [device checks](../FLASHING.md). Verify the table in your **own** original boot image before writing anything. Run from this directory, substituting your backup path:

   ```sh
   python3 -c "from pathlib import Path; from pack import board_table; board_table(Path('original-boot.img').read_bytes()); print('Reference table matches')"
   ```

   A mismatch, unreadable backup or unknown recovery path means **stop**. Matching is necessary, not sufficient. The reference table is also present at the end of `boot.img`; Linux uses a separate embedded tree.
2. The device must already have an ext4 system labelled `gustroot` on `userdata` (`mmcblk0p59`), systemd at `/usr/lib/systemd/systemd`, `/dev` and `/sys` mount points, the Novatek firmware at `/usr/lib/firmware/novatek/gust-nt36528.bin` and working hardware services. The executable `/usr/local/bin/charge-guard` must be enabled via `/etc/systemd/system/sysinit.target.wants/charge-guard.service` pointing to `/etc/systemd/system/charge-guard.service`. Do not substitute an empty service. Verify the actual temperature and charge limits before changing kernels.
3. Verify the [kernel assets](../kernel/) with `sha256sum -c SHA256SUMS`. Install the matching `modules.tar.gz` into a **staged root** (`tar -xzf modules.tar.gz -C /path/to/staged-root/usr` if `/lib` points to `usr/lib`) before booting. Preserve the original module tree. The release ABI is `7.4.0-rc7-next-20261215mt6768-gust.1`. This init does not configure a USB gadget, offer a root shell, or include phone firmware. Do not depend on USB networking for recovery.
4. Download `boot.img` and `boot.img.sha256` from the [release](https://github.com/jay3042005/GustLinux/releases/tag/kernel-7.4.0-rc7-gust.1). Run `sha256sum -c boot.img.sha256` or compare `certutil -hashfile boot.img SHA256` to the checksum file on Windows. With exactly one matching device in bootloader Fastboot and **only after the above checks**, the command is:

   ```bat
   fastboot flash boot_a boot.img
   ```

   Stop on failure. Do not run `fastboot boot` on this loader, change slots, erase userdata or relock. Restart manually and check `uname -r`, `findmnt /`, `systemctl is-active charge-guard` and temperature before charging. If the preflight fails, init requests shutdown. Unplug the cable to avoid a power-on loop. With Fastboot still accessible, restore your own verified previous image to `boot_a` to roll back; that does not restore erased user data.

### Rebuild

Use a Linux checkout of the **current boot sources**, not just the earlier kernel tag. Install `gcc-aarch64-linux-gnu`, `linux-libc-dev-arm64-cross`, `python3`, `tar` and `zstd`. From the repository root:

```sh
bash boot/build.sh /path/to/verified-release /path/to/original-boot.img /path/to/new-boot.img
```

The builder pins the DTB table by SHA-256 and creates a new header; no backup ramdisk, serial, partition dump or keys are copied. `init.c` uses nolibc from the kernel source asset. The ramdisk contains only mount points, a console device, static PID 1 and the matching power-off driver. It checks the reference modem reservation, partition, filesystem label, service and module prerequisites before handing off to systemd. An ext4 read-only mount may replay the journal. No filesystem is formatted.
