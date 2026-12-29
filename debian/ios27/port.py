#!/usr/bin/env python3
"""port.py STAGE POCO: copies the interface of ui into STAGE and fits it to Debian. Every change must hit."""
import shutil, sys
from pathlib import Path
R, W = Path(sys.argv[1]), Path(sys.argv[2])
Q = R / "etc/xdg/quickshell/phone"
shutil.copytree(W / "ui/phone", Q)

def edit(f, *pairs):
    s = f.read_text(encoding="utf-8").replace("\r\n", "\n")
    for old, new in pairs:
        if old not in s: sys.exit(f"{f.name}: not found: {old[:70]}")
        s = s.replace(old, new)
    f.write_text(s, encoding="utf-8", newline="\n")

b, f = R / "usr/bin", W / "debian/files"
b.mkdir(parents=True)
for n in "theme store startup gallery gallery-index messages screenshot record keyboard quit torch sleep charge-limit gpu".split():
    shutil.copy(f / f"phone-{n}", b); edit(b / f"phone-{n}")
edit(b / "phone-theme", ('home / ".config/quickshell/phone/assets/schemes"', 'Path("/etc/xdg/quickshell/phone/assets/schemes")'))
edit(b / "phone-gallery", ("$HOME/.config/quickshell/phone/", "/etc/xdg/quickshell/phone/"))
edit(b / "phone-messages", ("$HOME/.config/quickshell/phone/", "/etc/xdg/quickshell/phone/"))
edit(b / "phone-startup", ("/usr/local/bin/", "/usr/bin/"), ("systemd-|dbus", "systemd-|phosh|dbus"))
for p in Q.rglob("*.qml"):
    if "/usr/local/bin/phone-" in p.read_text(encoding="utf-8"): edit(p, ("/usr/local/bin/phone-", "/usr/bin/phone-"))
# The desktop on a laptop: ui/phone/desktop shows it, these connect it.
for n in "desk usb".split():
    shutil.copy(f / f"phone-{n}", b); edit(b / f"phone-{n}")
shutil.copy(W / "out/phone-desk-stream", b); shutil.copy(W / "out/matugen", b)
S = R / "usr/share/gust-ios27"; S.mkdir(parents=True)
shutil.copy(f / "hyprland.lua", S)
edit(S / "hyprland.lua", ("~/.config/quickshell/phone", "/etc/xdg/quickshell/phone"), ('exec_cmd("firefox")', 'exec_cmd("firefox-esr")'))
