# GustLinux

**Native Linux for the Xiaomi POCO C65 (`gust`).**

GustLinux runs a near-mainline Linux kernel directly on the phone. It is not a chroot, a container or a virtual machine on top of Android: Linux starts from the phone's bootloader and drives the hardware itself.

The goal is one phone-specific hardware layer that several distributions can share, so you can switch distributions without redoing the port.

> [!IMPORTANT]
> **[Kernel prerelease](https://github.com/jay3042005/GustLinux/releases/tag/kernel-7.4.0-rc7-gust.1) · [Kernel source and build instructions](kernel/) · [Arch mobile UI](arch-mobile-ui/) · [Recovery guide](FLASHING.md)**
>
> **[Flashable boot.img](boot/)** requires an existing, prepared GustLinux Arch root and the exact reference boot layout. It is not an OS installer. The public rebuild has not been boot-tested. Hardware results below come from one development phone.

## At a glance

| | |
|---|---|
| Kernel | Linux 7.4-rc7, based on the `mt6768-mainline` tree, plus drivers and patches for this phone |
| Working system | Arch Linux ARM with Hyprland and a touch interface |
| In development | Debian 13 "trixie" ARM64 with Phosh |
| Public release | Developer boot image, ARM64 kernel, device tree, modules, sources and mobile UI; no root filesystem image |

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

Tested on the development phone with Arch Linux ARM. "Working" means used successfully on that phone, not guaranteed on every unit.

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
| USB | Serial console and network connection to a computer |

### Partial or limited

| Feature | Current state |
|---|---|
| Cameras | All three take pictures. Colour and autofocus still need checks, especially in daylight |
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
| Motion and other sensors | Not enabled yet |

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

### Distribution status

| Distribution | Interface | Status |
|---|---|---|
| Arch Linux ARM | Hyprland | Runs on the development phone |
| Debian 13 ARM64 | Phosh | In development, not yet a supported option |

Other distributions are possible in principle, but none are supported today.

## Installation

[Build the Arch mobile interface](arch-mobile-ui/README.md) for a prepared system. The resulting archive is not a disk image. See the [Fastboot and recovery guide](FLASHING.md) for device checks, the known HyperOS vendor baseline and the limits of boot-only recovery. Its private development images are not included.

The [developer boot image](boot/) does not install a distribution. Before a complete Fastboot installer can ship, the project needs:

- [ ] A Debian system that boots and passes the same hardware checks as Arch
- [ ] Repeatable builds for the kernel, modules and distribution images
- [ ] Images without personal data, saved networks or device-specific identifiers
- [ ] A review of which firmware files may be redistributed
- [ ] Checks that stop installation on the wrong device
- [ ] Clear backup, installation and recovery instructions

Any future installation will need an unlocked bootloader and will erase the data on the phone. Images made for other phones, including similar MediaTek models, should not be flashed to this one.

## Roadmap

1. Finish Debian ARM64 with the shared hardware layer.
2. Boot-test the public kernel build with a clean root filesystem.
3. Prepare and test a Fastboot package.
4. Improve cameras, audio outputs, standby and mobile network support.
5. Investigate sensors and call audio.

There are no release dates.

## FAQ

**Does it run on top of Android?**
No. Linux boots directly and replaces Android on the phone.

**Can I use it as my daily phone?**
Not at this stage. There is no complete installable release, and calls do not work.

**Can I flash a normal Debian or Arch ARM64 image?**
No. It would lack the kernel, modules, firmware and charging service this phone needs.

**Will it work on my POCO C65?**
Unknown. Only one phone has been tested, and hardware can vary between units.

## Credits

GustLinux builds on the work of the Linux kernel, `mt6768-mainline`, Mesa and Panfrost, Arch Linux ARM, Debian, Hyprland and Phosh projects, and on published Xiaomi and MediaTek kernel sources.

GustLinux is an independent project. It is not affiliated with or endorsed by Xiaomi, POCO, MediaTek or any of the distributions named above.
