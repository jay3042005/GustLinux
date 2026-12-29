import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.modules.common.panels.lock

Scope {
    id: root
    LockContext { id: ctx; onUnlocked: Power.unlock() }
    Connections { target: Power; function onLockedChanged() { if (Power.locked) ctx.reset(); else if (!Desk.on) root.shade = false; } }
    // The real lock covers every screen, the laptop's too. While the desktop runs a window over
    // everything on the phone does it; when the desktop ends that one stays until the real one is there.
    property bool shade: false
    Connections { target: Desk; function onOnChanged() { if (Desk.on) root.shade = true; else if (!Power.locked) root.shade = false; } }
    WlSessionLock {
        locked: Power.locked && !Desk.on
        onSecureChanged: if (secure) root.shade = false
        WlSessionLockSurface {
            color: "black"
            LockFace { anchors.fill: parent; context: ctx }
        }
    }
    PanelWindow {
        visible: Power.locked && root.shade
        screen: Ui.screen
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        // The on-screen keyboard is in the top layer and comes to the front of it when it opens. So for the
        // password this goes down there; what is higher up (GestureBar, Popup) hides while the phone is locked.
        WlrLayershell.layer: typing ? WlrLayer.Top : WlrLayer.Overlay
        WlrLayershell.namespace: "phone-lock"
        // Typing on the laptop goes on when the phone locks; only the password box takes the keyboard.
        readonly property bool typing: visible && Power.on && face.entry
        onTypingChanged: { Desk.phoneTypes = typing; if (typing) taking.restart(); }
        // Exclusive takes the keyboard, but would then keep every touch from the on-screen keyboard.
        WlrLayershell.keyboardFocus: !typing ? WlrKeyboardFocus.None : taking.running ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
        Timer { id: taking; interval: 400 }
        color: "black"
        LockFace { id: face; active: root.shade; anchors.fill: parent; context: ctx }
    }
}
