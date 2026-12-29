# Arch mobile UI

The Quickshell configuration, Hyprland session configuration, launchers and helpers for the GustLinux phone interface. **This builds a file overlay, not an operating system or a Fastboot image.** It targets a prepared Arch Linux ARM system with a `poco` account (UID/GID 1000). No deployment or SSH access is involved.

## Build the overlay

From this directory on ARM64 Linux, use Bash, GNU coreutils, GNU tar, gzip, a C compiler and development files for Wayland, Mesa (GBM, EGL, GLES) and x264:

```sh
bash pack-mobile.sh
tar -tzf arch-mobile-ui.tar.gz
```

For cross compilation set `CC=aarch64-linux-gnu-gcc`, `CPPFLAGS` for the target headers and `LDFLAGS` for the target libraries. The recorder includes client bindings generated with wayland-scanner 1.26.0 for wlroots screencopy and virtual pointer, virtual keyboard and Linux DMA-BUF. They carry their own copyright notices. To run the gesture tests use `bun swipe-test.js`.

The Qt 6 shaders are included with source. To rebuild with Qt Shader Tools, run from this directory with `qsb` on PATH:

```sh
cd phone/shaders
for f in *.frag; do qsb --qt6 -O -o "$f.qsb" "$f" || exit 1; done
qsb --qt6 -O -DPLAIN -o film.frag.qsb glass.frag
```

## Runtime

Use a staging root, not your workstation or a live home directory. The overlay supplies a Hyprland Lua configuration and the `phone` Quickshell profile. It does not install dependencies, grant privileges or provide a kernel, firmware, charging service, modem service or desktop companion. The target needs Hyprland with Lua support, Quickshell with Qt 6, Python, and the GustLinux hardware services and permissions. Features such as Flatpak, camera, video capture and HomeLinux also depend on their respective runtimes (Flatpak, GTK/GStreamer, FFmpeg and Homedroid). Do not flash the archive.

In **Settings → Home Screen**, change grid density, labels, widgets and motion. **Settings → Apps** controls fast launch and application scaling. Fast launch starts the app during the transition; it does not make the app itself load faster. Some toolkits ignore scaling overrides.

## Credits

The shell uses components, fonts and colour schemes from [end4-pC](https://github.com/pctrade/end4-pC). See [GPL v3](phone/LICENSE), the [font notices](phone/assets/fonts/NOTICE.txt), [handwriting licences](phone/assets/fonts/handwriting/LICENSES.txt) and [OFL](fonts/OFL.txt).
