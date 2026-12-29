# GustLinux

**Native Linux for the Xiaomi POCO C65 (`gust`).**

GustLinux runs a near-mainline Linux kernel directly on the phone. It is not a chroot, a container or a virtual machine on top of Android: Linux starts from the phone's bootloader and drives the hardware itself.

The goal is one phone-specific hardware layer that several distributions can share, so you can switch distributions without redoing the port.

> [!IMPORTANT]
> **[Download the Debian 13 test release](https://github.com/jay3042005/GustLinux/releases/tag/debian-13-test2) · [Installation and recovery](FLASHING.md)**
>
> This is a test version for one phone model. It erases Android and all data. It runs on the development phone. **Before you install, the original Android must have started once since the last firmware flash or data wipe**, or Wi-Fi, Bluetooth and mobile data will be missing: their factory data comes from the phone itself.

## At a glance

| | |
|---|---|
| Kernel | Linux 7.4-rc7, based on the `mt6768-mainline` tree, plus drivers and patches for this phone |
| System | Debian 13 "trixie" ARM64 |
| Interface | iOS 27 style touch interface on Hyprland and Quickshell; Phosh takes over if it does not start |
| On a laptop | A desktop over the USB cable, with [PhoneDesktop.exe](https://github.com/jay3042005/GustLinux/releases/download/debian-13-test2/PhoneDesktop.exe) for Windows ([source](desktop-app/)) |
| Download | Zip with the system, the boot image and a Windows installer |

## What is in this repository

| Folder | Content |
|---|---|
| [`debian/`](debian/) | Builds the Debian image and the interface package, with the hardware services |
| [`ui/`](ui/) | The interface, the laptop desktop and the screen recorder |
| [`desktop-app/`](desktop-app/) | The Windows program that shows the phone's desktop |
| [`kernel/`](kernel/) | Kernel patches, drivers and device trees |
| [`boot/`](boot/) | Boot images |
| [`installer/`](installer/) | The Windows installer from the release |

## Device

| Part | Details |
|---|---|
| Phone | Xiaomi POCO C65, codename `gust` |
| Chip | MediaTek Helio G85 (MT6768 platform), 8 cores |
| Graphics | Mali-G52 MC2 |
| Memory and storage | 6 GB RAM and 128 GB eMMC on the development phone |
| Display | 720 × 1600, 60 and 90 Hz, Novatek NT36528 display and touch controller |
| Cameras | Main, front and macro |

Phones sold under the same name can contain different parts. Another display panel or camera sensor, for example, may need more driver work. Related models, including other `gale` family phones, are untested.

## Hardware support

Tested on one development phone. "Working" means used successfully on that phone, not guaranteed on every unit. Mobile data, SMS and standby were tested with an earlier system and not yet again with Debian.

### Working

| Feature | Notes |
|---|---|
| Display | Native panel driver, 60 and 90 Hz, brightness control |
| Touchscreen | Multi-touch |
| Graphics | OpenGL ES 3.1 through Mesa's Panfrost driver |
| CPU and GPU speed control | CPU up to 2.0 GHz |
| Storage | Internal eMMC |
| Wi-Fi | MediaTek's driver, adapted to this kernel |
| Bluetooth | Standard BlueZ stack; scanning and headphones tested |
| Speaker | 16-bit audio |
| Battery and charging | Battery level, temperature monitoring, fast charging and a charge limit |
| Buttons | Power and volume |
| Flashlight | On and off, no brightness levels |
| Rotation | Apps turn with the phone; the home and lock screen stay upright. There is a lock in the control center |
| USB | Serial console and network connection to a computer |

### Partial or limited

| Feature | Current state |
|---|---|
| Cameras | The drivers take pictures with all three, but they are not in the Debian image yet |
| Mobile data | Works on one tested SIM, with automatic network selection. 4G-only mode does not register |
| SMS | Implemented, but not yet confirmed with real messages in both directions |
| Standby | Suspend-to-idle works. Deep suspend is untested |
| Power off | Works with the cable out. With a cable in, the phone starts again, and the charging screen for that case needs more testing |
| Battery percentage | An estimate; not yet verified over a full charge and discharge |
| Headphones, earpiece and headset microphone | Untested, with no automatic headphone detection |
| Video recording | Works, but encoding uses the CPU because there is no hardware encoder driver |

### Not working

| Feature | Current state |
|---|---|
| Phone calls | Not supported; call audio is not connected |
| Fingerprint reader | No sensor responded in tests on the development phone |

**Do not rely on GustLinux for calls, including emergency calls.**

## How it boots

```text
Stock Xiaomi bootloader
        │
        ▼
Boot image (boot partition)
  ├─ Linux kernel with the GustLinux device tree built in
  ├─ Stock device tree, kept for the bootloader
  └─ Small startup system (initramfs)
        │
        ▼
Distribution (userdata partition)
  ├─ Matching kernel modules
  ├─ Device firmware
  ├─ Hardware services
  └─ Desktop and apps
```

Three details matter on this phone:

- **There are two device trees.** The bootloader reads one from the boot image for its own early hardware setup, so the stock copy stays in place. Linux uses its own, built into the kernel, and takes only details such as memory size and reserved regions from the bootloader.
- **The original boot chain stays.** GustLinux does not replace the preloader, the bootloader or the secure firmware.
- **Android is replaced.** The distribution uses the partition that holds Android's apps and personal data, so installing it erases them.

## Changing distributions

A generic ARM64 image will not work by itself. Each distribution needs the same hardware layer:

| Component | Shared between distributions? |
|---|---|
| Kernel, device tree and initramfs | Yes, in the boot image |
| Kernel modules | Yes, but they must come from the same build as the kernel |
| Wi-Fi, Bluetooth, touch and other firmware | Yes, installed into each system |
| Services for charging, Wi-Fi, Bluetooth, the modem and cameras | Same purpose, adapted and packaged for each distribution |
| Packages, desktop and settings | No, chosen by the distribution |

The charging service is essential. It applies current and temperature limits, so a system without it is not a complete port, even if it boots.

A distribution's own kernel package must not replace the GustLinux kernel, because it would lack the drivers and device tree for this phone.

Debian 13 with this interface is the only system released here. Others are possible in principle, but not supported.

## Installation

1. Unlock the bootloader, start Android once, and back up everything you want to keep. Get the original firmware for your phone and region, so that you can go back.
2. Download the zip from the [release page](https://github.com/jay3042005/GustLinux/releases/tag/debian-13-test2) and unpack all of it.
3. Switch the phone off, hold Volume Down + Power until FASTBOOT shows, and connect it to a Windows PC.
4. Start `install.bat` and type `ERASE` when it asks.
5. Choose a name, username, PIN and time zone on the phone.

The installer stops if the phone is not a `gust`, is locked, uses slot b, or a file is damaged. It writes only `userdata` and `boot_a` and makes slot a the active one. Read [Installation and recovery](FLASHING.md) first.

## Roadmap

1. Test on other units.
2. Put the camera drivers into the Debian image.
3. Check mobile data, SMS and standby again on Debian.
4. Investigate call audio and the fingerprint reader.

There are no release dates.

## FAQ

**Does it run on top of Android?**
No. Linux boots directly and replaces Android on the phone.

**Can I use it as my daily phone?**
Not at this stage. It is a test version, and calls do not work, including emergency calls.

**Can I flash a normal Debian ARM64 image?**
No. It would lack the kernel, modules, firmware and charging service this phone needs.

**Will it work on my POCO C65?**
Unknown. Only one phone has been tested, and hardware can vary between units.

## Credits

GustLinux builds on the work of the Linux kernel, `mt6768-mainline`, Mesa and Panfrost, Debian, Hyprland, Quickshell, end4-pC and Phosh projects, and on published Xiaomi and MediaTek kernel sources.

The interface is under [GPL v3](ui/phone/LICENSE), the kernel work under [GPL v2](kernel/COPYING). The Wi-Fi, Bluetooth and touch firmware in the release belongs to Xiaomi, MediaTek and Novatek.

GustLinux is an independent project. It is not affiliated with or endorsed by Xiaomi, POCO, MediaTek or any of the distributions named above.
