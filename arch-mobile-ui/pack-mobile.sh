#!/bin/bash
# Build an offline overlay; never contact or modify a phone.
set -euo pipefail
cd "$(dirname "$0")"
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
root=$stage/root
q=$root/home/poco/.config
bin=$root/usr/local/bin
share=$root/usr/share
mkdir -p "$q/quickshell" "$q/hypr" "$bin"
cp -r phone "$q/quickshell/"
install -m644 files/hyprland.lua "$q/hypr/"
install -Dm644 -t "$share/backgrounds/phone" wallpapers/*.jpg
install -Dm644 -t "$share/fonts/phone" fonts/*.ttf
install -Dm644 -t "$share/licenses/arch-mobile-ui" fonts/OFL.txt phone/assets/fonts/{Apache-2.0,NOTICE}.txt phone/LICENSE
install -Dm644 -t "$share/applications" files/*.desktop
install -Dm644 -t "$share/icons/hicolor/256x256/apps" phone/assets/icons/phone-{gallery,camera,messages}.png
install -Dm644 -t "$share/icons/hicolor/scalable/apps" files/phone-server.svg
install -m755 -t "$bin" files/phone-{shell,theme,apps,startup,keyboard,quit,store,server,gallery,gallery-index,camera,messages,desk,desk-shell,record,screenshot}

cc=${CC:-cc}
case $("$cc" -dumpmachine) in
    aarch64*-linux-*) ;;
    *) echo 'Use an ARM64 Linux compiler (set CC for cross compilation).' >&2; exit 1 ;;
esac
# CPPFLAGS and LDFLAGS allow a separate target SDK for cross builds.
build() {
    local name=$1
    shift
    "$cc" -O2 -Wall -Wextra ${CPPFLAGS:-} -o "$bin/$name" "recorder/$name.c" \
        recorder/{screencopy,dmabuf}.c ${LDFLAGS:-} "$@" -lwayland-client -lgbm -lEGL -lGLESv2 -pthread
}
build phone-capture
build phone-desk-stream recorder/{vpointer,vkeyboard}.c -lx264

# The target's poco account is uid/gid 1000. Do not archive its home directory itself.
chmod -R u+rwX,go+rX,go-w "$root"
tar -C "$root" --owner=0 --group=0 -cf "$stage/base.tar" usr
tar -C "$root" --owner=1000 --group=1000 -rf "$stage/base.tar" home/poco/.config/{quickshell/phone,hypr/hyprland.lua}
gzip -nc "$stage/base.tar" >"$stage/mobile.tar.gz"
mv "$stage/mobile.tar.gz" arch-mobile-ui.tar.gz
