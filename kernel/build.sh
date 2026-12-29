#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
# Build in a fresh Linux directory. Never deploy or flash anything.
set -euo pipefail
src=$(realpath -e "${1:?Usage: bash build.sh source-directory new-build-directory}")
mkdir "${2:?Provide a new build directory}"
b=$(realpath "$2")
cd "$(dirname "$0")"
export ARCH=arm64 CROSS_COMPILE=${CROSS_COMPILE:-aarch64-linux-gnu-}
export KBUILD_BUILD_USER=gust KBUILD_BUILD_HOST=linux KBUILD_BUILD_VERSION=1
export LOCALVERSION=-gust.1
linux=$b/linux
out=$b/out
pkg=$b/package
mkdir -p "$out" "$pkg/lib/firmware"
cp -a "$src/linux" "$linux"
cp -a "$src/connsys" "$b/connsys"
patch --batch --fuzz=0 -d "$linux" -p1 < linux.patch
patch --batch --fuzz=0 -d "$b/connsys" -p1 < connsys.patch
cp board/*.dts "$linux/arch/arm64/boot/dts/mediatek/"
cp board/gust_* "$linux/arch/arm64/kernel/"
cp board/panel-xiaomi-gust.c "$linux/drivers/gpu/drm/panel/"
cp gust.config "$out/.config"
km() { make -s -j"${JOBS:-$(nproc)}" -C "$linux" O="$out" "$@"; }
km olddefconfig
dtb=mt6768-xiaomi-gust.dtb
km "mediatek/$dtb"
cp "$out/arch/arm64/boot/dts/mediatek/$dtb" "$linux/arch/arm64/kernel/gust.dtb"
km Image.gz modules
release=$(cat "$out/include/config/kernel.release")
mod=$pkg/lib/modules/$release
mkdir -p "$mod/extra"
cp "$out/arch/arm64/boot/Image.gz" "$pkg/"
cp "$out/arch/arm64/boot/dts/mediatek/$dtb" "$pkg/"
cp "$out/.config" "$pkg/config"
cp "$out"/modules.{order,builtin,builtin.modinfo} "$mod/"
while read -r obj; do
    ko=${obj%.o}.ko
    install -Dm644 "$out/$ko" "$mod/kernel/$ko"
done < "$out/modules.order"
sed -i 's|^|kernel/|;s/\.o$/.ko/' "$mod/modules.order"
cp -r modules modem camera "$b/"
cp modules/gust_overlay.c "$b/modem/"
cp modules/gust_overlay.c "$src"/isp/*.[ch] "$linux/drivers/dma-buf/"{dma-heap.c,heaps/system_heap.c} "$b/camera/"
python3 camera/mk-tables.py "$src/sensors" "$b/camera/gust_sensor_tables.h"
python3 camera/patch-isp.py "$b/camera"
mkdir "$b/hid"
cp "$linux/drivers/hid/"{hid-microsoft.c,uhid.c,hid-ids.h} "$b/hid/"
echo 'obj-m := hid-microsoft.o uhid.o' > "$b/hid/Makefile"
for dir in modules modem camera hid connsys; do
    km M="$b/$dir" KCFLAGS="-Wno-error -fmacro-prefix-map=$b=." modules
    find "$b/$dir" -type f -name '*.ko' -exec install -m644 -t "$mod/extra" {} +
done
find "$mod" -name '*.ko' -exec "${CROSS_COMPILE}strip" --strip-debug {} +
for d in gust-extra.dtso gust-sensors.dtso camera/gust-camera.dtso modem/gust-modem.dtso; do
    cpp -nostdinc -undef -x assembler-with-cpp -I "$linux/include" "$d" |
        "$out/scripts/dtc/dtc" -q -@ -I dts -O dtb -o "$pkg/lib/firmware/$(basename "$d" .dtso).dtbo" -
done
depmod -b "$pkg" "$release"
printf 'Built %s in %s\n' "$release" "$pkg"
