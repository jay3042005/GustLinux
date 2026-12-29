import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.modules.common
import qs.services

// Volume keys.
Scope {
    id: root
    property int way: 0
    function step() {
        const a = Audio.sink?.audio;
        if (!a) return;
        a.muted = false;
        a.volume = Math.max(0, Math.min(1, Math.round((a.volume + way * 0.05) * 20) / 20));
        hide.restart();
        if (a.volume <= 0 || a.volume >= 1) repeat.stop(); // also when a release got lost
    }
    function begin(w) { way = w; repeat.interval = 400; repeat.restart(); step(); }
    Timer { id: repeat; repeat: true; onTriggered: { interval = 90; root.step(); } }
    Timer { id: hide; interval: Config.options.osd.timeout }
    GlobalShortcut { appid: "phone"; name: "volumeUp"; onPressed: root.begin(1); onReleased: repeat.stop() }
    GlobalShortcut { appid: "phone"; name: "volumeDown"; onPressed: root.begin(-1); onReleased: repeat.stop() }

    PanelWindow {
        screen: Ui.screen
        id: win
        anchors { top: true; left: true }
        margins.top: 130
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "phone-volume"
        color: "transparent"
        mask: Region {}
        visible: hide.running || pill.k > 0
        implicitWidth: 60
        implicitHeight: 170
        // Slides out of the left edge.
        Glass {
            id: pill
            property real k: hide.running ? 1 : 0
            Behavior on k { Glide { duration: 340 } }
            x: 12 - (1 - k) * 60; y: 10; width: 38; height: 150; radius: 19
            dark: true; solid: 0.75
            TallSlider { anchors.fill: parent; radius: 19; touchable: false; value: Audio.sink?.audio?.muted ? 0 : Audio.value; symbol: value === 0 ? "volume_off" : value < 0.5 ? "volume_down" : "volume_up" }
        }
    }
}
