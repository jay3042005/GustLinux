//@ pragma AppId phone-messages
//@ pragma Env LANG=C.UTF-8
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
// The Messages app, a program of its own like the Gallery. Started by phone-messages; MESSAGES_TO = open this conversation.
import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.messages

ShellRoot {
    // Not Theme.qml: that one also changes the system's colours.
    FileView {
        path: Config.state + "/colors.json"
        blockLoading: true
        onLoaded: {
            const dark = Config.options.appearance.dark, set = JSON.parse(text())[dark ? "dark" : "light"];
            for (const key in set) {
                const name = "m3" + key.replace(/_([a-z])/g, g => g[1].toUpperCase());
                if (name in Appearance.m3colors) Appearance.m3colors[name] = set[key];
            }
            Appearance.m3colors.darkmode = dark;
            for (const k of ["main", "numbers", "title"]) Appearance.font.variableAxes[k] = {};
        }
    }
    IpcHandler { target: "messages"; function open(peer: string): void { Texts.open(peer); } }
    FloatingWindow {
        id: win
        title: "Messages"
        color: Appearance.m3colors.m3background
        onClosed: Qt.quit()
        Component.onCompleted: { Texts.window = win; const to = Quickshell.env("MESSAGES_TO"); if (to) Texts.open(to); }
        Chats { id: front; width: parent.width; height: parent.height }
        PageStack {
            z: 6
            open: Texts.peer !== ""
            ready: Texts.shown !== ""
            under: front
            onBack: Texts.close()
            page: Chat {}
        }
        PageStack {
            z: 7
            open: Texts.writing
            under: front
            onBack: Texts.writing = false
            page: NewChat {}
        }
    }
}
