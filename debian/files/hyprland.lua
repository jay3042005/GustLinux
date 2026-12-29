-- POCO C65: 720x1600, touch only. The interface is ~/.config/quickshell/phone.
-- 60 or 90 Hz, from Settings
local rate = "90"
local f = io.open((os.getenv("HOME") or "") .. "/.local/state/phone/config.json")
if f then rate = f:read("a"):match('"refreshRate"%s*:%s*(%d+)') or rate; f:close() end
hl.monitor({ output = "", mode = "720x1600@" .. rate, position = "auto", scale = 2 })
hl.monitor({ output = "DSI-1", mode = "720x1600@" .. rate, position = "0x0", scale = 2 })
hl.on("hyprland.start", function ()
  hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
  hl.exec_cmd("phone-shell")
end)
-- No blur: it takes the GPU 11 ms a frame, all there is at 90 Hz.
hl.config({
    general = { gaps_in = 0, gaps_out = 0, border_size = 0, layout = "dwindle", col = { active_border = "rgba(9ecaffff)", inactive_border = "rgba(00000000)" } },
    decoration = { rounding = 0, shadow = { enabled = false }, blur = { enabled = false } },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    misc = { force_default_wallpaper = 0, disable_hyprland_logo = true, disable_splash_rendering = true, background_color = "rgb(000000)", allow_session_lock_restore = true },
    -- share_states 0: a Shift left on by the on-screen keyboard must not count for the side buttons
    input = { kb_layout = "us", follow_mouse = 1, virtualkeyboard = { share_states = 0 }, touchdevice = { output = "DSI-1" } },
    cursor = { no_warps = true },
})
-- Curves from end4-pC
hl.curve("phone", { type = "bezier", points = { {0.05, 0.7}, {0.1, 1} } })
-- Apps grow out of their icon in the interface (Zoom.qml), so Hyprland itself only fades.
hl.animation({ leaf = "workspaces", enabled = false })
hl.animation({ leaf = "windows", enabled = false })
hl.animation({ leaf = "fade", enabled = true, speed = 2, bezier = "phone" })
hl.animation({ leaf = "layers", enabled = false })
-- The keyboard and the volume indicator stay usable on the lock screen.
hl.layer_rule({ match = { namespace = "osk" }, above_lock = 2 })
hl.layer_rule({ match = { namespace = "phone-volume" }, above_lock = 1 })
hl.layer_rule({ match = { namespace = "phone-keyboard-hide" }, above_lock = 2 })
-- Dialogs of other programs, like the file picker, cover the app that asked.
hl.window_rule({ match = { class = "org.gnome.Nautilus|xdg-desktop-portal-gtk", float = true }, maximize = true })
-- Windows that Android apps open on top of themselves: Google sign-in, file picker, settings.
hl.window_rule({ match = { class = "com.google.android.gms|com.android.(documentsui|settings)" }, maximize = true })
-- Buttons on the side, handled in Power.qml and Volume.qml
-- Hyprland 0.55 passes only the press on by itself, so the release has its own line.
for key, name in pairs({ XF86PowerOff = "power", XF86AudioRaiseVolume = "volumeUp", XF86AudioLowerVolume = "volumeDown" }) do
  hl.bind(key, hl.dsp.global("phone:" .. name), { locked = true, ignore_mods = true })
  hl.bind(key, hl.dsp.global("phone:" .. name), { locked = true, ignore_mods = true, release = true })
end
-- The desktop on a laptop (phone-desk) is a second screen called DESK. The phone has the workspaces 1 to 40, the laptop 101 to 110.
for i = 1, 40 do hl.workspace_rule({ workspace = tostring(i), monitor = "DSI-1" }) end
for i = 101, 110 do hl.workspace_rule({ workspace = tostring(i), monitor = "DESK", default = i == 101, gaps_in = 4, gaps_out = 8, border_size = 2 }) end
hl.window_rule({ match = { workspace = "r[101-110]" }, rounding = 12 })
-- Our own apps are made for the width of a phone.
hl.window_rule({ match = { workspace = "r[101-110]", class = "org.quickshell|phone-messages" }, float = true, size = { 420, 600 }, center = true })
-- Keys, all from the laptop. Super alone opens the search.
hl.bind("SUPER + SUPER_L", hl.dsp.event("desk-apps"), { release = true, ignore_mods = true })
for key, name in pairs({ ["SUPER + Tab"] = "Windows", ["SUPER + N"] = "Panel", ["CTRL + ALT + Delete"] = "Panel", ["SUPER + I"] = "Settings", ["SUPER + SHIFT + S"] = "Shot" }) do
  hl.bind(key, hl.dsp.global("phone:desk" .. name))
end
hl.bind("SUPER + L", hl.dsp.exec_cmd("qs -c phone ipc call phone power off"))
hl.bind("SUPER + Return", hl.dsp.exec_cmd("kgx"))
hl.bind("SUPER + W", hl.dsp.exec_cmd("firefox"))
hl.bind("SUPER + E", hl.dsp.exec_cmd("nautilus --new-window"))
hl.bind("SUPER + Q", hl.dsp.window.close())
hl.bind("ALT + F4", hl.dsp.window.close())
hl.bind("ALT + Tab", hl.dsp.window.cycle_next())
hl.bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen" }))
hl.bind("SUPER + D", hl.dsp.window.fullscreen({ mode = "maximized" }))
hl.bind("SUPER + V", hl.dsp.window.float({ action = "toggle" }))
hl.bind("SUPER + J", hl.dsp.layout("togglesplit"))
for _, d in ipairs({ "left", "right", "up", "down" }) do
  hl.bind("SUPER + " .. d, hl.dsp.focus({ direction = d }))
  hl.bind("SUPER + SHIFT + " .. d, hl.dsp.window.move({ direction = d }))
end
for i = 1, 5 do
  hl.bind("SUPER + " .. i, hl.dsp.focus({ workspace = 100 + i }))
  hl.bind("SUPER + SHIFT + " .. i, hl.dsp.window.move({ workspace = 100 + i, follow = false }))
end
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true })
