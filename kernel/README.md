# POCO C65 (`gust`) ARM64 kernel

[Download the developer prerelease](https://github.com/jay3042005/GustLinux/releases/tag/kernel-7.4.0-rc7-gust.1). **Do not flash any of these files directly.** `Image.gz` is the compressed ARM64 kernel, not an Android boot image. The matching `mt6768-xiaomi-gust.dtb` is already embedded in Linux. It does not replace the stock device tree used by Xiaomi's bootloader. This rebuild has not been boot-tested on hardware.

The release includes the kernel, Linux DTB, `config`, a `modules.tar.gz` tree with modules and runtime overlays, and `gust-kernel-source.tar.zst`. Use the supplied `SHA256SUMS` to check the downloaded assets. GitHub's automatic source ZIP contains only this repository; download the **named source archive** for the pinned upstream trees too.

This is not an installer. A working system also needs a compatible boot header, stock DTB, initramfs, device firmware and a prepared root filesystem with charging and hardware services. Neither Android partition backups nor those runtime components are supplied. Do not mix these modules with a different build, including the earlier development kernel. See [device checks and recovery](../FLASHING.md) before changing anything.

## Rebuild from the source asset

Use a Linux filesystem with symlinks, case sensitivity and no spaces in the build path. On Ubuntu 24.04 the build uses `build-essential gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu bc bison flex libssl-dev libelf-dev libncurses-dev python3 perl patch kmod zstd gzip device-tree-compiler`. From an empty working directory containing the downloaded assets:

```sh
sha256sum -c SHA256SUMS
tar --zstd -xf gust-kernel-source.tar.zst
JOBS=6 bash gust-kernel/kernel/build.sh gust-kernel build
```

The script uses a new build directory and writes `build/package/`. To use the repository's port files instead, run `bash kernel/build.sh /absolute/path/to/gust-kernel /absolute/path/to/new-build` from the repo root. The archive includes the board sources, upstream inputs and scripts, not the private build directory. Linux generates a new module signing key locally. Build timestamps and keys can differ; do not expect identical checksums across rebuilds. The packaged `.ko` files are stripped and unsigned; no signing key is distributed.

## Source layout and licensing

- `linux.patch`, `board/` and `gust.config`: changes against [mt6768-mainline/linux](https://github.com/mt6768-mainline/linux/commit/988bfd24ea4f8efde5cd74cb280cb01afdc9bed0). The early boot hook keeps the bootloader's RAM map, initrd and reserved memory while using the embedded board tree. Includes the NT36528 display driver and touch and charger changes.
- `modules/`, `modem/` and `camera/`: board drivers and device tree overlays. Camera inputs use the ISP sources from [techo5](https://github.com/HuskerMinion/techo5/commit/5025a80fe7ae6c9d8257c0e326727e1e4d21072c) and three sensor drivers from [Xiaomi gale kernel](https://github.com/Mayuri-Chan/android_kernel_xiaomi_gale/commit/7159b4fda6890ed7ba458a8373e75e67cbcb3339). HID helpers use the included Linux tree.
- `connsys.patch`: connectivity changes against [mt6768-mainline/connsys](https://github.com/mt6768-mainline/connsys/commit/25fde1bf90bbce0c18d02ebe243aa1895aab9030). No radio firmware or unit calibration is provided.
- The Linux kernel is GPL-2.0 with the Linux syscall exception. See [COPYING](COPYING), the Linux tree's `COPYING` and `LICENSES/`, and each file's own license notices. Unrelated upstream test key fixtures, a test executable and example connectivity binaries are omitted.
