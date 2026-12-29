# POCO C65: installation and recovery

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

The tested phone is POCO C65 `gust`, SKU `c3upg`, family `gale`, slot **a**, unlocked, 128 MiB per download. Confirm the model and variant independently; the family name alone is not enough. If a result is unknown, a different slot is active, Fastboot is userspace (fastbootd), the phone is locked, or hardware differs, do not install. Nothing here is validated on another unit.

## Install Debian

Download the zip from the [release page](https://github.com/jay3042005/GustLinux/releases/tag/debian-13-test2), unpack all of it, bring the phone into bootloader Fastboot and start `install.bat`. It checks its own files and the phone, asks for `ERASE`, writes `userdata` and `boot_a`, makes slot a active and restarts the phone. What happened is in `install-log.txt`.

- **It erases Android and all data.**
- **Before you install, the original Android must have started once since the last firmware flash or data wipe.** Android fills the `nvdata` partition at its first start. Debian copies the Wi-Fi, Bluetooth and SIM factory data from there and never writes it.
- At each start Debian marks slot a as working in the `misc` partition, as Android does. Without that the bootloader changes to slot b after a few starts, where no system is.
- The first start can take longer. Then choose a name, username, PIN and time zone on the phone.
- SSH is off. To turn it on: `sudo systemctl enable --now ssh`.
- If the installer stops with an error, the phone stays in Fastboot. Read the message, correct the cause and start it again.

## Which HyperOS firmware?

Debian uses the bootloader and the firmware that are already on the phone. It was built and used with the Global firmware **HyperOS OS1.0.5.0.UGPMIXM** (Android 14). Other versions may work, but are untested. Do not downgrade just to match it: anti-rollback can stop the phone from starting.

## Go back to HyperOS

The installer replaces Android, so you need a complete official Xiaomi Fastboot ROM for the exact model and sales region, not an OTA zip. See the [Xiaomi ROM portal](https://c.mi.com/global/miuidownload/index).

- **Never use a script or option with "lock" in its name.** [Mi Flash can default to delete and lock](https://www.mi.com/global/support/faq/details/KA-07238). Locking with the wrong software can leave the phone unusable.
- Xiaomi's script writes the whole phone, including its protected start firmware. Use only a version that is not older than the firmware already on the phone.
- If the version is unclear or Fastboot does not appear, use an authorized Xiaomi repair center.

- If HyperOS stays on its logo after GustLinux `debian-13-test1`: that version stored the year so that Android read 2094. Later versions store it correctly.

## Never

- Never write preloader, lk, tee, gz, md1img, partition tables, nv*, persist, protect*, proinfo or calibration partitions by hand, and never use someone else's copies of them.
- `fastboot boot` crashed the bootloader on this phone. Do not use it.
- Slot b is not a tested way back.
- `Image.gz` from the [kernel prerelease](kernel/README.md) is not a boot image. Do not flash it.
- Do not leave the phone charging unattended if `systemctl is-active charge-guard` does not say `active`.
