#!/bin/bash
# Makes out/phone-capture and out/phone-desk-stream. Needs the Debian 13 arm64 development files of
# Wayland, Mesa (GBM, EGL, GLES) and x264. Cross build: set CC, CPPFLAGS (headers) and LDFLAGS (libraries).
set -euo pipefail
cd "$(dirname "$0")"
O=../../out; mkdir -p $O
cc=${CC:-cc}
[[ $("$cc" -dumpmachine) == aarch64*-linux-* ]] || { echo 'Use an ARM64 Linux compiler (set CC).' >&2; exit 1; }
build() {
    local n=$1; shift
    "$cc" -O2 -Wall -Wextra ${CPPFLAGS:-} -I. -o "$O/$n" "$n.c" screencopy.c dmabuf.c "$@" ${LDFLAGS:-} -lwayland-client -lgbm -lEGL -lGLESv2 -lpthread
}
build phone-capture
build phone-desk-stream vpointer.c vkeyboard.c ${X264:--lx264}
