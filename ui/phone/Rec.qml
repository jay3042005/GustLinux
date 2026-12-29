pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Screen recording: counts down, records, and leaves a notification that opens the video.
Singleton {
    id: root
    readonly property bool on: recorder.running
    property int left: 0            // seconds until it starts
    readonly property bool busy: on || left > 0
    property int seconds: 0
    readonly property string clock: on ? Math.floor(seconds / 60) + ":" + String(seconds % 60).padStart(2, "0") : String(left)
    property string file
    property real since
    property bool ending: false
    function toggle() { if (busy) stop(); else left = 3; }
    function stop() {
        left = 0;
        if (!on || ending) return;
        ending = true;
        recorder.signal(2);
        hard.start();
    }
    Timer {
        interval: 1000; repeat: true; running: root.busy
        onTriggered: {
            if (root.on) {
                root.seconds = Math.round((Date.now() - root.since) / 1000);
                if (Sys.disk >= 97) root.stop();
                return;
            }
            root.left--;
            if (root.left === 1) Ui.close();
            else if (root.left === 0) {
                root.file = Quickshell.env("HOME") + "/Videos/Screen Recordings/" + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH.mm.ss") + ".mp4";
                root.seconds = 0; root.since = Date.now(); root.ending = false;
                recorder.running = true;
            }
        }
    }
    Timer { id: hard; interval: 5000; onTriggered: recorder.signal(9) }
    Process {
        id: recorder
        command: ["phone-record", "start", root.file, Config.options.phone.recordSound]
        onExited: code => {
            hard.stop();
            Quickshell.execDetached(code === 0 ? ["phone-record", "saved", root.file] : ["notify-send", "Screen recording failed", "The recorder stopped with error " + code + "."]);
        }
    }
}
