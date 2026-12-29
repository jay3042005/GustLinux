#!/bin/bash
# WSL as root: makes out/gust-ios27.deb from ui. Install it with apt, with trixie-backports in the sources.
set -euo pipefail
cd "$(dirname "$0")/../.."
D=debian/ios27
R=$(mktemp -d); trap 'rm -rf "$R"' EXIT
python3 $D/port.py "$R" "$PWD"
i() { install -D "$@"; }
i -m755 -t $R/usr/bin $D/{phone-shell,phone-apps,gust-ui}
i -m755 -t $R/usr/libexec/gust-ios27 $D/{session,first-config}
i -m755 -t $R/usr/bin out/phone-capture
i -m644 -t $R/usr/lib/udev/rules.d $D/{70-gust-touch,90-gust-backlight}.rules
i -m644 -t $R/usr/lib/systemd/system debian/files/phone-usb.service
sed -i 's#/usr/local/bin/#/usr/bin/#' $R/usr/lib/systemd/system/phone-usb.service
mkdir $R/usr/lib/systemd/system/multi-user.target.wants; ln -s ../phone-usb.service $R/usr/lib/systemd/system/multi-user.target.wants/
i -m644 debian/files/nm-usb.conf $R/usr/lib/NetworkManager/conf.d/gust-usb.conf
i -m644 -t $R/usr/share/applications debian/files/phone-{settings,store,gallery,messages}.desktop
i -m644 -t $R/usr/share/icons/hicolor/256x256/apps ui/phone/assets/icons/phone-{gallery,messages}.png
i -m644 -t $R/usr/share/backgrounds/phone ui/wallpapers/*.jpg
i -m644 -t $R/usr/share/fonts/phone ui/fonts/*.ttf
i -m644 ui/phone/LICENSE $R/usr/share/doc/gust-ios27/copyright
i -m644 out/matugen.LICENSE $R/usr/share/doc/gust-ios27/matugen.LICENSE
i -m644 debian/files/hyprland-portals.conf $R/etc/xdg/xdg-desktop-portal/hyprland-portals.conf
sed -i 's/FileChooser=nautilus/FileChooser=gust-nautilus/' $R/etc/xdg/xdg-desktop-portal/hyprland-portals.conf
i -m644 debian/files/nautilus.portal $R/usr/share/xdg-desktop-portal/portals/gust-nautilus.portal
i -m644 debian/files/org.gnome.Nautilus.service $R/usr/local/share/dbus-1/services/org.gnome.Nautilus.service
mkdir -p $R/etc/{sudoers.d,systemd/system/phosh.service.d}
cat > $R/etc/sudoers.d/gust-ios27 <<'S'
#1000 ALL=(root) NOPASSWD: /usr/bin/phone-charge-limit 80, /usr/bin/phone-charge-limit 90, /usr/bin/phone-charge-limit 100
#1000 ALL=(root) NOPASSWD: /usr/bin/phone-sleep ""
#1000 ALL=(root) NOPASSWD: /usr/bin/phone-gpu ""
#1000 ALL=(root) NOPASSWD: /usr/bin/phone-startup
#1000 ALL=(root) NOPASSWD: /usr/bin/phone-torch on, /usr/bin/phone-torch off
S
cat > $R/etc/systemd/system/phosh.service.d/zz-ios27.conf <<'S'
[Service]
ExecStart=
ExecStart=/usr/sbin/capsh --noamb -- -c "exec /usr/libexec/gust-ios27/session"
S
mkdir $R/DEBIAN
(cd $R; find etc -type f -printf '/%p\n' | grep -v '^/etc/xdg/quickshell' > DEBIAN/conffiles)
cat > $R/DEBIAN/control <<S
Package: gust-ios27
Version: 1.2.1
Architecture: arm64
Maintainer: poco <poco@localhost>
Section: x11
Installed-Size: $(du -sk $R | cut -f1)
Depends: hyprland (>= 0.55), quickshell (>= 0.3), qml6-module-qtmultimedia, qml6-module-qtquick-effects, qt6-wayland, qt6-svg-plugins, qt6-image-formats-plugins, squeekboard, grim, foot, nautilus, libnotify-bin, pulseaudio-utils, xdg-desktop-portal-gtk, flatpak, python3-gi, gir1.2-flatpak-1.0, papirus-icon-theme, gpiod, brightnessctl, procps, sudo, phosh-core, pipewire-bin, iproute2, wl-clipboard, slurp, imagemagick, libx264-164, libgles2, libegl1, libgbm1
Recommends: firefox-esr, gnome-calculator, gnome-text-editor, gnome-console, ffmpeg
Description: iOS 27 style interface for the POCO C65
 Home screen, lock screen, control center, search and settings, on Hyprland and
 Quickshell. Phosh stays installed and takes over if this does not start.
 With a USB cable and the program Phone Desktop on a Windows laptop the phone
 is also a desktop computer.
S
find $R -type f -exec chmod 644 {} +; chmod -R u=rwX,go=rX $R; chmod 440 $R/etc/sudoers.d/gust-ios27; chmod 755 $R/DEBIAN $R/usr/bin/* $R/usr/libexec/gust-ios27/*
sed -i 's/\r$//' $R/usr/bin/phone-{shell,apps,theme,store,gallery,messages,desk,usb,screenshot} $R/usr/lib/systemd/system/*.service $R/usr/lib/NetworkManager/conf.d/* $R/usr/libexec/gust-ios27/* $R/usr/share/applications/*.desktop $R/usr/lib/udev/rules.d/*
dpkg-deb --root-owner-group -Zxz -b $R out/gust-ios27.deb
