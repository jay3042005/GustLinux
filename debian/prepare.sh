#!/bin/bash
# Build in WSL only. This script accepts no block devices and never calls fastboot.
set -euo pipefail
cd "$(dirname "$0")/.."
W=${GUST_WORK:?set it to an empty folder on a Linux disk}
K=${GUST_KERNEL:?set it to the kernel build folder}
V=$(cat "$K/include/config/kernel.release")
[[ $EUID == 0 ]]
[[ -d $W/base && ! -L $W/base && ! -e $W/base/var/lib/pacman ]]
! grep -q "$W/base/" /proc/mounts || exit 1
D=$(mktemp -d "$W/phone.XXXXXXXX")
echo "Staging: $D"
R=$D/root
cp -a --reflink=auto "$W/base" "$R"
S=$R/etc/systemd/system
M=$R/usr/lib/modules/$V
F=$R/usr/lib/firmware
c() { chroot "$R" /usr/bin/env -i HOME=/root PATH=/usr/sbin:/usr/bin:/sbin:/bin LANG=C.UTF-8 "$@"; }
[[ $(c dpkg --print-architecture) == arm64 && $(cat "$R/etc/debian_version") == 13.* ]]
[[ -z $(c dpkg --audit) && ! -e $R/usr/sbin/policy-rc.d ]]
# Only portable hardware drivers and calibration for this handset, not another OS root.
mkdir -p "$M/updates" "$F/novatek" "$R/etc/modules-load.d" "$R/etc/modprobe.d"
while read -r mod; do
  file=${mod%.o}.ko
  install -Dm644 "$K/$file" "$M/kernel/$file"
done < "$K/modules.order"
cp "$K"/modules.builtin{,.modinfo} "$M/"
sed 's/\.o$/.ko/' "$K/modules.order" > "$M/modules.order"
install -m644 -t "$M/updates" "${GUST_CONNSYS:?set it to the folder with the Wi-Fi and Bluetooth modules}"/*.ko out/snd/{gust_*,uhid,hid-microsoft}.ko out/modem/gust_modem{,ov}.ko out/sensors/gust_sensorov.ko
while read -r -d '' mod; do [[ $(modinfo -F vermagic "$mod") == "$V "* ]] || { echo "Module mismatch: $mod"; exit 1; }; done < <(find "$M" -type f -name '*.ko' -print0)
depmod -b "$R" -e -F "$K/System.map" "$V" 2>"$D/depmod.log"
if [[ -s $D/depmod.log ]]; then cat "$D/depmod.log"; exit 1; fi
install -m644 -t "$F" out/snd/gust-extra.dtbo out/sensors/gust-sensors.dtbo firmware/wifi/{soc1_0_*,WIFI_RAM_CODE_soc1_0*,WMT_SOC.cfg,wifi.cfg,BT_FW.cfg}
# mt6768-WIFI (calibration and MAC address of one phone) never goes in: gust-wifi copies the phone's own.
install -m644 firmware/wifi/novatek_ts_hdl_fw.bin "$F/novatek/gust-nt36528.bin"
printf 'blacklist %s\n' btif_drv wmt_drv wmt_chrdev_wifi wlan_drv_gen4m_6768 mtk_stp_hci mtk_stp_gnss >"$R/etc/modprobe.d/gust-connsys.conf"
echo 'options gust_overlay file=gust-extra.dtbo' >"$R/etc/modprobe.d/gust.conf"
echo 'options gust_sensorov file=gust-sensors.dtbo' >"$R/etc/modprobe.d/gust-sensors.conf"
printf '%s\n' gust_backlight gust_overlay gust_sensorov gust_boost gust_battery gust_poweroff uhid >"$R/etc/modules-load.d/gust.conf"
install -Dm644 -t "$R/usr/share/alsa/ucm2/gust" debian/ucm/{gust,HiFi}.conf
mkdir -p "$R/usr/share/alsa/ucm2/conf.d/gust"
ln -s ../../gust/gust.conf "$R/usr/share/alsa/ucm2/conf.d/gust/gust.conf"
install -Dm644 -t "$R/etc/wireplumber/wireplumber.conf.d" debian/ucm/50-gust.conf
install -Dm755 -t "$R/usr/local/bin" debian/files/{charge-guard,gust-wifi,gust-idle,gust-bt,gust-slot,fastboot}
install -Dm644 -t "$S" debian/files/gust-{wifi,idle,bt,slot}.service
install -Dm644 debian/files/wifi-powersave.conf "$R/etc/NetworkManager/conf.d/gust-wifi.conf"
install -Dm644 debian/files/sleep-gust.conf "$R/etc/systemd/sleep.conf.d/gust.conf"
# SIM: driver, service and text messages. The modem's factory files are copied on the phone, never put in the image.
install -m644 -t "$F" out/modem/gust-modem.dtbo
echo 'options gust_modemov file=gust-modem.dtbo' >"$R/etc/modprobe.d/gust-modem.conf"
install -Dm755 -t "$R/usr/local/bin" debian/files/phone-modem
install -Dm755 -t "$R/usr/local/libexec" debian/phone-modem-files
install -Dm644 -t "$R/usr/local/lib/phone-modem" debian/files/phone_texts.py
install -Dm644 -t "$S" debian/files/phone-modem.service
mkdir -p "$S/phone-modem.service.d"
printf '[Service]\nExecStartPre=/usr/local/libexec/phone-modem-files\n' >"$S/phone-modem.service.d/files.conf"
install -d -o 1000 -g 1000 -m700 "$R/var/lib/phone-messages"
# SIM end
printf 'ma=2000\nlimit=80\n' >"$R/etc/charge-guard.conf"
cat >"$S/charge-guard.service" <<'EOF'
[Unit]
Description=POCO battery temperature and charge limits
StartLimitIntervalSec=0
DefaultDependencies=no
After=systemd-modules-load.service
Before=sysinit.target shutdown.target
Conflicts=shutdown.target
[Service]
ExecStart=/usr/local/bin/charge-guard
Restart=always
RestartSec=1
[Install]
WantedBy=sysinit.target
EOF
sed -i -e 's/^PercentageCritical=.*/PercentageCritical=10.0/' -e 's/^PercentageAction=.*/PercentageAction=3.0/' -e 's/^CriticalPowerAction=.*/CriticalPowerAction=PowerOff/' "$R/etc/UPower/UPower.conf"
install -d "$R/etc/phosh" "$R/etc/systemd/logind.conf.d" "$R/etc/systemd/journald.conf.d" "$S/serial-getty@ttyGS0.service.d"
printf '[core]\nxwayland=false\n\n[output:DSI-1]\nscale = 2\n' >"$R/etc/phosh/phoc.ini"
printf '[Login]\nHandlePowerKey=ignore\nIdleAction=ignore\n' >"$R/etc/systemd/logind.conf.d/gust.conf"
printf '[Journal]\nSystemMaxUse=100M\n' >"$R/etc/systemd/journald.conf.d/gust.conf"
printf '[zram0]\nzram-size = ram / 2\ncompression-algorithm = lz4\n' >"$R/etc/systemd/zram-generator.conf"
# Password-protected serial recovery. Never open ttyGS0 from PID 1 while disconnected.
cat >"$S/serial-getty@ttyGS0.service.d/gust.conf" <<'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --keep-baud 115200 %I dumb
StandardInput=null
StandardOutput=null
TTYPath=
TTYReset=no
TTYVHangup=no
EOF
printf 'LABEL=gustroot / ext4 rw,noatime,x-systemd.growfs 0 1\n' >"$R/etc/fstab"
echo gust-debian >"$R/etc/hostname"
echo '127.0.1.1 gust-debian' >>"$R/etc/hosts"
ln -sfn /usr/share/zoneinfo/Asia/Manila "$R/etc/localtime"
rm -f "$R"/etc/ssh/ssh_host_* "$R/var/lib/dbus/machine-id" "$R/var/lib/systemd/random-seed"
ln -s /etc/machine-id "$R/var/lib/dbus/machine-id"
: >"$R/etc/machine-id"
c useradd -m -u 1000 -G audio,video,render,sudo,netdev -s /bin/bash poco
c passwd -l root >/dev/null
(umask 077; python3 -c 'import secrets; print(10000000+secrets.randbelow(90000000))' >"$D/initial-pin")
{ printf 'poco:'; cat "$D/initial-pin"; } | c chpasswd
install -Dm755 -t "$R/usr/local/libexec" debian/{first-session,gust-welcome,gust-setup-apply,gust-rename,gust-wake}
install -Dm644 debian/81-gust-wake.rules "$R/etc/udev/rules.d/81-gust-wake.rules"
install -m644 debian/gust-wake@.service "$S/"
# The image ships no host keys, so every install makes its own when SSH first starts.
mkdir -p "$S/ssh.service.d"
printf '[Service]\nExecStartPre=\nExecStartPre=/usr/bin/ssh-keygen -A\nExecStartPre=/usr/sbin/sshd -t\n' >"$S/ssh.service.d/gust.conf"
install -Dm644 debian/welcome.html "$R/usr/local/share/gust/welcome.html"
install -m644 -t "$S" debian/gust-setup{.socket,@.service}
install -Dm600 /dev/null "$R/etc/gust-setup.pending"
mkdir -p "$S/phosh.service.d"
cat >"$S/phosh.service.d/first-run.conf" <<'EOF'
[Service]
ExecStartPre=-+/usr/local/libexec/gust-rename
ExecStart=
ExecStart=/usr/sbin/capsh --noamb -- -c "exec /usr/local/libexec/first-session"
LimitCORE=0
EOF
cp out/gust-ios27.deb "$R/root/"; c dpkg -i /root/gust-ios27.deb; rm "$R/root/gust-ios27.deb"
c visudo -cqf /etc/sudoers.d/gust-ios27
systemctl --quiet --root="$R" enable gust-setup.socket
systemctl --quiet --root="$R" disable ssh.service ssh.socket NetworkManager-wait-online.service
systemctl --quiet --root="$R" mask hibernate.target hybrid-sleep.target suspend-then-hibernate.target
systemctl --quiet --root="$R" enable phone-modem.service charge-guard.service gust-wifi.service gust-bt.service gust-idle.service gust-slot.service phosh.service NetworkManager.service bluetooth.service systemd-resolved.service systemd-timesyncd.service serial-getty@ttyGS0.service
systemctl --quiet --root="$R" set-default graphical.target
systemctl --quiet --root="$R" --global enable pipewire.socket pipewire-pulse.socket wireplumber.service
# Check the actual ARM64 executables under binfmt/QEMU and service paths before packing.
c /usr/lib/systemd/systemd --version | head -1
c phosh-session --version
c phoc --version
c python3 -B -c 'import runpy; g=runpy.run_path("/usr/local/bin/charge-guard"); x=g["Limits"](); x.update(350); assert not x.off; x.update(500); assert x.off; x.update(470); assert not x.off; x.update(0); assert x.off; assert g["full"](80,80,False)'
c id poco
c python3 -I -c 'import runpy; runpy.run_path("/usr/local/libexec/gust-welcome"); runpy.run_path("/usr/local/libexec/gust-setup-apply"); runpy.run_path("/usr/local/libexec/gust-wake")'
c sh -n /usr/local/libexec/first-session
c sh -n /usr/local/libexec/gust-rename
grep -q "^const TAKEN = \[\];" "$R/usr/local/share/gust/welcome.html"
systemctl --root="$R" is-enabled --quiet gust-setup.socket
for driver in gust_backlight gust_sensorov gust_modem gust_modemov gust_poweroff gust_battery gust_overlay gust_sound gust_sleep wlan_drv_gen4m_6768 mtk_stp_hci novatek-nvt-ts-spi; do c modprobe -n -S "$V" "$driver"; done
for unit in phone-modem phosh charge-guard gust-wifi gust-bt gust-idle gust-slot NetworkManager serial-getty@ttyGS0; do systemctl --root="$R" is-enabled --quiet "$unit.service"; done
[[ ! -e $R/home/poco/.ssh && ! -e $R/root/.ssh && ! -e $R/usr/bin/pacman && -x $R/usr/bin/Hyprland && -x $R/usr/bin/qs && -x $R/usr/libexec/gust-ios27/session && -e $R/usr/lib/aarch64-linux-gnu/dri/panfrost_dri.so ]]
[[ $(c passwd -S poco) == 'poco P '* && $(c passwd -S root) == 'root L '* ]]
[[ ! -e $R/usr/bin/qemu-aarch64-static ]]
I=$D/debian-userdata.img
truncate -s 4G "$I.partial"
mkfs.ext4 -q -F -L gustroot -m 1 -d "$R" "$I.partial"
e2fsck -fn "$I.partial"
mv "$I.partial" "$I"
[[ $(blkid -p -s LABEL -o value "$I") == gustroot ]]
for item in /usr/lib/systemd/systemd /usr/local/bin/charge-guard /usr/bin/phoc /usr/bin/phosh-session /usr/bin/phosh-osk-stub /usr/lib/modules/$V/updates/gust_poweroff.ko /usr/lib/firmware/novatek/gust-nt36528.bin /etc/systemd/system/sysinit.target.wants/charge-guard.service /etc/systemd/system/graphical.target.wants/phosh.service; do
  debugfs -R "stat $item" "$I" 2>/dev/null | grep -q '^Inode:' || { echo "Missing $item"; exit 1; }
done
debugfs -R 'cat /usr/lib/os-release' "$I" 2>/dev/null | head -6
python3 debian/split-sparse.py "$I" "$D/parts"
(cd "$D"; sha256sum debian-userdata.img parts/*.simg >SHA256SUMS; sha256sum -c --quiet SHA256SUMS)
echo "DEBIAN-READY $D"
