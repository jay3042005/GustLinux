#!/bin/bash
# Run with WSL root. Work only in the dedicated build tree, never on a block device.
set -euo pipefail
cd "$(dirname "$0")/.."
W=${GUST_WORK:?set it to an empty folder on a Linux disk}
R=$W/base
[[ $EUID == 0 && ! -L $R && ! -e $R/.gust-ready ]]
if [[ ! -d $R ]]; then
  debootstrap --foreign --variant=minbase --arch=arm64 --include=ca-certificates --force-check-gpg trixie "$R" https://deb.debian.org/debian
fi
unshare --mount --propagation private bash -es -- "$R" <<'EOF'
r=$1
mount -t proc proc "$r/proc"
mount -t tmpfs tmpfs "$r/run"
mount -t tmpfs tmpfs "$r/dev"
for d in null zero random urandom tty; do touch "$r/dev/$d"; mount --bind /dev/$d "$r/dev/$d"; done
mkdir "$r/dev/pts"; mount -t devpts -o newinstance devpts "$r/dev/pts"
ln -s pts/ptmx "$r/dev/ptmx"; ln -s /proc/self/fd "$r/dev/fd"
c(){ chroot "$r" /usr/bin/env -i HOME=/root PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C "$@"; }
if [[ -x $r/debootstrap/debootstrap ]]; then c /debootstrap/debootstrap --second-stage; fi
[[ $(c dpkg --print-architecture) == arm64 ]]
if [[ -L $r/etc/resolv.conf ]]; then mkdir -p "$r/run/systemd/resolve"; cp -L /etc/resolv.conf "$r/run/systemd/resolve/stub-resolv.conf"
else cp -L /etc/resolv.conf "$r/etc/resolv.conf"; fi
cp out/gust-ios27.deb "$r/root/"
c bash -s <debian/packages.sh
rm "$r/root/gust-ios27.deb"
EOF
