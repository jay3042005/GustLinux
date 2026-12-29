# Interface

The iOS 27 style interface of GustLinux: a Quickshell shell on Hyprland, made for a 720x1600 touch screen. `debian/ios27/build.sh` packs it as the Debian package `gust-ios27`.

| Folder | Content |
|---|---|
| `phone/` | Home screen, lock screen, control center, search, app switcher and settings |
| `phone/desktop/` | The desktop that appears on a laptop over USB: menu bar, dock, app grid, control center, window buttons |
| `recorder/` | Screen recording, and the video and input stream for the laptop. `build.sh` compiles both |
| `fonts/`, `wallpapers/` | Installed with the interface |

`bun swipe-test.js` runs the gesture tests. The shaders are included compiled. To rebuild them with Qt Shader Tools:

```sh
cd phone/shaders
for f in *.frag; do qsb --qt6 -O -o "$f.qsb" "$f" || exit 1; done
qsb --qt6 -O -DPLAIN -o film.frag.qsb glass.frag
```

## Credits

Some components, fonts and colour schemes come from [end4-pC](https://github.com/pctrade/end4-pC). See [GPL v3](phone/LICENSE), the [font notices](phone/assets/fonts/NOTICE.txt), [handwriting licences](phone/assets/fonts/handwriting/LICENSES.txt) and [OFL](fonts/OFL.txt). The Wayland protocol files in `recorder/` carry their own notices.
