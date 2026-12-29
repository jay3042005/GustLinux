# GustLinux

GustLinux is a native Linux port for the Xiaomi POCO C65 (`gust`, MediaTek Helio G85). The goal is to switch Linux distributions without replacing the phone-specific kernel or losing hardware support.

## Status

Arch Linux ARM boots on the development phone with Hyprland, touchscreen input, Mali-G52 graphics, Wi-Fi, audio, and battery monitoring. Debian ARM64 support is in development.

The boot image contains the kernel and device tree. Each distribution also needs matching kernel modules, firmware, and services for hardware such as the charger. A generic ARM64 image alone is not enough.

This initial commit contains documentation only. There is no flashable release yet.
