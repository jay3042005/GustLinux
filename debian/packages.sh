#!/bin/bash
# Run in a fresh ARM64 trixie minbase under WSL (qemu-aarch64 binfmt).
set -eu
export DEBIAN_FRONTEND=noninteractive LC_ALL=C
printf '#!/bin/sh\nexit 101\n' >/usr/sbin/policy-rc.d
chmod 755 /usr/sbin/policy-rc.d
cat >/etc/apt/sources.list <<EOF
deb https://deb.debian.org/debian trixie main
deb https://deb.debian.org/debian trixie-updates main
deb https://deb.debian.org/debian-security trixie-security main
deb https://deb.debian.org/debian trixie-backports main
EOF
printf 'Package: linux-image-* flash-kernel u-boot-* grub-*\nPin: version *\nPin-Priority: -1\n' >/etc/apt/preferences.d/gust
apt-get -o APT::Update::Error-Mode=any update
apt-get -y --no-install-recommends install systemd-sysv systemd-timesyncd systemd-resolved udev kmod e2fsprogs \
  sudo openssh-server dbus-user-session libpam-systemd python3 iproute2 procps iw wpasupplicant rfkill bluez \
  phosh-core iio-sensor-proxy phosh-mobile-settings phosh-osk-stub gnome-console libcap2-bin kbd libgl1-mesa-dri mesa-utils \
  pipewire-alsa wireplumber alsa-utils alsa-ucm-conf gpiod upower brightnessctl evtest libcamera-ipa pipewire-libcamera \
  gstreamer1.0-libcamera systemd-zram-generator curl nano
# The iOS 27 interface with all it needs; prepare.sh puts the newest .deb over it. Backports are only taken when named.
B=trixie-backports
apt-get -y --no-install-recommends install /root/gust-ios27.deb libxkbcommon0/$B libxkbcommon-x11-0/$B libxkbregistry0/$B \
  firefox-esr gnome-calculator gnome-text-editor ffmpeg
apt-get clean
rm /usr/sbin/policy-rc.d
