# Debian image

Makes the Debian 13 ARM64 system for the POCO C65. Run everything as root in Linux or WSL with ARM64 emulation (`qemu-aarch64` registered in binfmt). The scripts never write to a phone or a disk device.

| Script | Result |
|---|---|
| `ui/recorder/build.sh` | `out/phone-capture`, `out/phone-desk-stream` |
| `debian/ios27/build.sh` | `out/gust-ios27.deb`, the interface |
| `debian/build.sh` | `$GUST_WORK/base`, plain Debian with all packages |
| `debian/prepare.sh` | `$GUST_WORK/phone.*/`, the image, its parts for fastboot and the first password in `initial-pin` |

## What you must supply

These are not in this repository because they are build results or belong to someone else.

| Path | What |
|---|---|
| `GUST_WORK` | An empty folder on a Linux file system, about 20 GB |
| `GUST_KERNEL` | The kernel build folder (`O=`) from [`kernel/`](../kernel/), with modules |
| `GUST_CONNSYS` | Folder with the Wi-Fi and Bluetooth modules |
| `out/snd/`, `out/modem/`, `out/sensors/` | The `.ko` files and `.dtbo` overlays of `kernel/modules`, `kernel/modem`, `uhid`, `hid-microsoft` and the sensors |
| `out/matugen`, `out/matugen.LICENSE` | [matugen](https://github.com/InioX/matugen) for ARM64 |
| `firmware/` | Wi-Fi, Bluetooth and touch firmware from the vendor partition of the phone |

`kernel/build.sh` puts all modules in one folder and names its kernel differently from the released image. Sort its files into the folders above, and flash a boot image with the same kernel: modules only load in the kernel they were built with.

The Wi-Fi calibration is not part of the image. `gust-wifi` copies it from the phone's own `nvdata` partition at the first start.
