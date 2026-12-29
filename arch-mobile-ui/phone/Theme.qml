pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Feeds the colours made by phone-theme into Appearance.
Singleton {
    id: root
    property var sets: null       // { dark: {role: colour}, light: {...} }
    property var schemes: ({})    // the ready-made schemes, for the settings
    readonly property bool dark: Config.options.appearance.dark
    readonly property var palette: Config.options.appearance.palette
    readonly property string recipe: JSON.stringify({ wallpaper: Config.options.background.wallpaperPath, type: palette.type, accent: palette.accentColor,
        scheme: palette.namedScheme, primary: palette.namedSchemePrimary, dark: dark })

    function apply() {
        const set = sets?.[dark ? "dark" : "light"];
        if (!set) return;
        for (const key in set) {
            const name = "m3" + key.replace(/_([a-z])/g, g => g[1].toUpperCase());
            if (name in Appearance.m3colors) Appearance.m3colors[name] = set[key];
        }
        Appearance.m3colors.darkmode = dark;
    }
    function scheme() {
        const s = (k, v) => Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", k, v]);
        s("color-scheme", dark ? "prefer-dark" : "prefer-light");
        s("gtk-theme", dark ? "Adwaita-dark" : "Adwaita");
    }
    onSetsChanged: apply()
    onDarkChanged: { apply(); scheme(); Quickshell.execDetached(["pkill", "-x", "squeekboard"]); }
    onRecipeChanged: make.restart()
    // The weights come from the font itself.
    Component.onCompleted: { for (const k of ["main", "numbers", "title"]) Appearance.font.variableAxes[k] = {}; scheme(); make.restart(); }
    Timer { id: make; interval: 150; onTriggered: Quickshell.execDetached(["phone-theme", root.recipe]) }

    FileView {
        path: Config.state + "/colors.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.sets = JSON.parse(text())
    }
    FileView {
        path: Config.state + "/schemes.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.schemes = JSON.parse(text())
    }
}
