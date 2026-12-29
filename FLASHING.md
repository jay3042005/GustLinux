# POCO C65: choosing a recovery path and installing GustLinux

**If a custom ROM just stopped booting, stop before flashing.** Do not format data, change slots, downgrade firmware, or lock the bootloader. Record the last successful boot, what you flashed, what still appears on screen and the exact error. Disconnect other Android devices. If the phone supplies your home DNS, arrange temporary DNS before taking it offline.

## Windows: identify the current state first

Use [Google Platform Tools](https://developer.android.com/tools/releases/platform-tools). In Command Prompt in the platform-tools directory, with the phone already in bootloader Fastboot, these commands only read information:

```bat
fastboot --version
fastboot devices
fastboot getvar product
fastboot getvar current-slot
fastboot getvar unlocked
fastboot getvar is-userspace
fastboot getvar max-download-size
```

Do not share the serial number. If no device appears, check USB cable and Windows driver. If Android still boots, back up personal data and record the full OS build and region first. If recovery works, preserve files there before any repair. If the phone appears only briefly as MediaTek preloader, that is not Fastboot. Stop and seek Xiaomi service rather than experimenting with low-level writes.

The tested phone is POCO C65 `gust`, SKU `c3upg`, family `gale`, slot **a**, unlocked, 128 MiB per download. Confirm the model and variant independently; the family name alone is not enough. If a result is unknown, a different slot is active, Fastboot is userspace (fastbootd), the phone is locked, or hardware differs, do not use the write examples below. Nothing here is validated on another unit.

## Which HyperOS?

The working port was made after a One UI 6 port, not a clean stock install. Extracted vendor files report `V816.0.5.0.UGPMIXM`. The corresponding [Global firmware listing](https://xmfirmwareupdater.com/hyperos/gale/stable/OS1.0.5.0.UGPMIXM) is **HyperOS OS1.0.5.0.UGPMIXM**, Android 14. Vendor component Android versions are not the system version. This is a reference, not a required downgrade or proof of the retail region. A custom ROM can change boot image layout, vendor or firmware even if its name looks compatible. The exact fault is unknown until we know which stage fails.

## Choose the right restore

- **Arch is intact, only the boot image changed:** on the original test phone only, recover the matching Linux boot image. This does not reconstruct a lost root filesystem. From the private `poco-c65` folder, check `certutil -hashfile out\good\boot-linux-arch.img SHA256` against `b812ee78572579677d20036be5038735aa84f665aee3807c63a3ad323ddc0c1f`. Only after confirming the checks above, a backup of the current boot image and the matching original root: `fastboot flash boot_a out\good\boot-linux-arch.img`. Stop on failure. Restart manually after success.
- **Return to the previous recovery:** the private `backup\stock-20261222\boot_a.img` contains TWRP. It is not a factory HyperOS boot image. For the original phone and matching firmware only, verify it against the `boot_a.img` entry of `sha256.txt` first. `fastboot flash boot_a backup\stock-20261222\boot_a.img` replaces Linux boot with that recovery. It does not recreate Android or user data. Do not use this backup on another phone.
- **Return to factory HyperOS:** the backup omits `super` and `userdata`. A complete compatible official Xiaomi Fastboot ROM for the exact model and original sales region is needed, not an OTA ZIP. Treat this as a full wipe. [Xiaomi ROM portal](https://c.mi.com/global/miuidownload/index). Xiaomi's Windows utility is Mi Flash. [Xiaomi warns it can default to delete and lock](https://www.mi.com/global/support/faq/details/KA-07238). Never select a lock option here. Even a non-locking script can overwrite protected boot firmware. Do not run a bulk flash script on this port. If the stock package requires those writes, the version or anti-rollback status is unclear, or Fastboot is unavailable, use an authorized Xiaomi repair center.

Never write preloader, lk, tee, gz, md1img, partition tables, nv*, persist, protect*, proinfo or calibration partitions. Do not use someone else's partition dumps. `fastboot boot` crashed the loader on this device; slot B is not a verified fallback.

## Public boot image for a prepared Arch system

Read the [boot image prerequisites, checksum, flash and rollback procedure](boot/README.md). Only `boot.img` is packaged for `boot_a`. It requires matching modules and a prepared Arch root, not stock Android. It has not been tested on hardware. The private files below are not needed for this path.

## Linux installation order (developer images only)

**Do not use the [kernel prerelease](kernel/README.md) as a Fastboot image.** `Image.gz` has no Android boot header, initramfs or stock bootloader DTB. Neither it nor the standalone Linux DTB, modules or source archive can replace the private images in the examples below.

There is no public complete image yet. `arch-mobile-ui.tar.gz` is a UI overlay, **not** flashable. The old private `out\arch-userdata.img` lacks Quickshell and the power-off module and contains a configured SSH authorized-keys file. Do not distribute it or use it as the new mobile release.

1. Back up files, original boot, system and userdata separately and verify recovery access. Do not proceed with a broken or unidentified custom-ROM base. Verify checksums for both artifacts and the kernel/module build match. The boot image must keep the original bootloader DTB, matching header and Linux device tree. The root must be ext4 labeled `gustroot`, sized for the actual userdata partition, with matching firmware, modules, systemd, power-off driver and enabled charge guard.
2. On the original device only, first test the verified RAM-only Linux image `out\good\boot-linux-charge.img` (SHA-256 `3b1cd9aa698ade713daa36e3f2906d138d0719e609bc03dfb51f735abf15dfe4`). After backing up boot and checking the device, `fastboot flash boot_a out\good\boot-linux-charge.img`. Manually start it, check display, touch, USB console, temperature and charging. The development USB console is privileged; connect only to a trusted PC. If any check fails, stop before replacing userdata.
3. Return manually to bootloader Fastboot and repeat identification. **Only for a fresh installation with explicit permission to erase all userdata**, the CMD syntax for a verified matching raw image is `fastboot -S 100M flash userdata gustroot.img` from its directory. `gustroot.img` is an example filename, not a supplied release. This option requests sparse transfers below the observed limit. The original installation used pre-split sparse parts; the automatic split path is not device-tested. Never continue after an error. Skip this step when restoring boot with intact Linux data.
4. Flash the verified matching Linux boot image as in the Arch recovery step. Restart manually. Check `uname -r`, `findmnt /`, `systemctl is-active charge-guard`, `lsmod`, touchscreen, wireless and battery temperature before regular use. Do not leave it charging unattended if protection is missing.
