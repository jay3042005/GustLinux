#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-only
set -euo pipefail
here=$(dirname "$(realpath "$0")")
assets=${1:?Usage: bash build.sh release-directory original-boot.img new-boot.img}
board=${2:?Provide the reference boot image or DTB table}
output=${3:?Provide a new output path}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
tar --zstd -xf "$assets/gust-kernel-source.tar.zst" -C "$work" gust-kernel/linux/tools/include/nolibc
"${CROSS_COMPILE:-aarch64-linux-gnu-}gcc" -Os -Wall -Wextra -Werror -static -nostdlib -fno-stack-protector \
    -fno-asynchronous-unwind-tables -fno-builtin -s -isystem "$work/gust-kernel/linux/tools/include/nolibc" \
    -DRELEASE='"7.4.0-rc7-next-20261215mt6768-gust.1"' "$here/init.c" -o "$work/init"
python3 "$here/pack.py" "$assets" "$board" "$work/init" "$output"
