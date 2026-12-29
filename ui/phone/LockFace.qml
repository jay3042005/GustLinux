import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.panels.lock
import qs.modules.common.widgets

// Lock screen: clock, notifications, swipe up.
Item {
    id: root
    required property LockContext context
    property bool active: true      // there are two, see Lock.qml
    property bool entry: false      // password box shown
    property real pull: 0           // how far the finger has gone up
    readonly property real away: entry || Power.menu ? 1 : Math.min(1, pull / 260)
    function write() { passwordBox.forceActiveFocus(); Ui.keyboard("show"); }
    function open() { if (Config.options.phone.askPassword) entry = true; else Power.unlock(); }
    onEntryChanged: if (entry) write(); else { Ui.keyboard("hide"); context.clearText(); }
    Behavior on pull { enabled: !swipe.pressed; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    // It also opens by itself when the phone locks while something was being typed.
    Connections { target: Ui; function onKeyboardUpChanged() { if (root.active && Ui.keyboardUp && Power.locked && !root.entry) Ui.keyboard("hide"); } }
    Connections { target: Power; function onOnChanged() { root.entry = false; root.pull = 0; } function onMenuChanged() { root.entry = false; } function onAsked() { if (root.visible) root.open(); } }

    Image { anchors.fill: parent; source: "file://" + Config.options.background.wallpaperPath; sourceSize: Qt.size(720, 1600); fillMode: Image.PreserveAspectCrop }
    Frost { id: frost }
    property real veil: away
    Behavior on veil { enabled: !swipe.pressed; Glide {} }
    ShaderEffect { anchors.fill: parent; property var source: frost.soft; opacity: root.veil; visible: opacity > 0 }
    Rectangle { anchors.fill: parent; color: "black"; opacity: 0.06 + 0.24 * root.veil }

    MouseArea {
        id: swipe
        anchors.fill: parent
        property real from
        onPressed: e => from = e.y
        onPositionChanged: e => root.pull = Math.max(0, from - e.y)
        onReleased: {
            if (root.pull > 90 && !root.entry && !Power.menu) root.open();
            else if (root.entry) { if (mouseY - from > 90) root.entry = false; else root.write(); }   // down goes back, a tap brings the keyboard
            else if (root.pull < 10) Power.menu = false;
            root.pull = 0;
        }
        onCanceled: root.pull = 0
    }

    StatusIcons { anchors { right: parent.right; rightMargin: 24 } y: 9 }

    Item {
        id: face
        anchors.fill: parent
        opacity: 1 - root.veil
        visible: opacity > 0
        scale: 1 - 0.05 * root.veil
        transform: Translate { y: -root.pull * 0.6 }
        MaterialSymbol { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 38 } visible: Config.options.phone.askPassword; text: "lock"; iconSize: 24; fill: 1; color: "white" }
        BigClock { id: clock; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 74 } }
        Column {
            anchors { left: parent.left; right: parent.right; margins: 12; bottom: parent.bottom; bottomMargin: 116 }
            spacing: 8
            StyledText { visible: Sys.notifications.values.length > 3; anchors.horizontalCenter: parent.horizontalCenter; text: "+" + (Sys.notifications.values.length - 3) + " more"; color: "white"; font.weight: Font.Medium }
            Repeater {
                model: ScriptModel { values: Sys.notifications.values.slice(-3) }
                NotifCard { required property var modelData; width: parent.width; notif: modelData; passive: true; own: true; dark: true; clock: Qt.point(root.width / 2, 160) }
            }
        }
        StyledText { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 36 } text: Sys.charging ? Sys.battery + "% Charged" : "Swipe up to open"; color: "white"; opacity: 0.85; font { pixelSize: Appearance.font.pixelSize.smallie; weight: Font.Medium } }
        Rectangle { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 } width: 134; height: 5; radius: 2.5; color: "white"; opacity: 0.9 }
        Toggle { x: 34; anchors { bottom: parent.bottom; bottomMargin: 42 } width: 52; height: 52; symbol: Sys.torch ? "flashlight_on" : "flashlight_off"; tone: "#1c1c1e"; toggled: Sys.torch; onSwitched: Sys.toggleTorch() }
        Toggle { anchors { right: parent.right; rightMargin: 34; bottom: parent.bottom; bottomMargin: 42 } width: 52; height: 52; symbol: toggled ? "notifications_off" : "notifications"; tone: "#ff3b30"; toggled: Audio.sink?.audio?.muted ?? false; onSwitched: if (Audio.sink?.audio) Audio.sink.audio.muted = !Audio.sink.audio.muted }
    }

    PowerButtons {
        visible: Power.menu
        anchors { left: parent.left; right: parent.right; margins: 24; verticalCenter: parent.verticalCenter }
    }

    ChargePill { anchors.horizontalCenter: parent.horizontalCenter; y: root.entry || Power.menu ? 64 : 222; rise: 30 }

    Rectangle { visible: root.entry; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 22; color: "black" } // under the keyboard

    // The checking is done by LockContext.qml of end4-pC.
    Column {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 190 }
        width: 290
        spacing: 16
        opacity: root.entry && !Power.menu ? 1 : 0
        visible: opacity > 0
        scale: root.entry ? 1 : 0.88
        Behavior on opacity { NumberAnimation { duration: 200 } }
        Behavior on scale { Spring {} }
        MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: "lock"; iconSize: 40; fill: 1; color: "white" }
        StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: root.context.unlockInProgress ? "Checking…" : GlobalStates.screenUnlockFailed ? "Wrong Password" : "Enter Password"; color: "white"; font { pixelSize: 21; weight: Font.DemiBold } }
        Glass {
            id: field
            width: parent.width; height: 50; radius: 25
            dark: true; frost: null; solid: 0.2
            transform: Translate { id: shake }
            SequentialAnimation {
                id: no
                loops: 3
                NumberAnimation { target: shake; property: "x"; to: 11; duration: 45 }
                NumberAnimation { target: shake; property: "x"; to: -11; duration: 80 }
                NumberAnimation { target: shake; property: "x"; to: 0; duration: 45 }
            }
            Connections { target: GlobalStates; function onScreenUnlockFailedChanged() { if (GlobalStates.screenUnlockFailed) no.restart(); } }
            MouseArea { anchors.fill: parent; onClicked: root.write() }
            TextInput {
                id: passwordBox
                TapHandler { gesturePolicy: TapHandler.DragThreshold; onTapped: root.write() }
                anchors { fill: parent; leftMargin: 52; rightMargin: 52 }
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                clip: true
                color: "white"; selectionColor: "transparent"; selectedTextColor: "white"
                font { family: Appearance.font.family.main; pixelSize: 17; letterSpacing: 3 }
                enabled: !root.context.unlockInProgress
                onEnabledChanged: if (enabled && root.entry) forceActiveFocus()
                echoMode: TextInput.Password; passwordCharacter: "●"
                inputMethodHints: Qt.ImhSensitiveData
                onTextChanged: root.context.currentText = text
                onAccepted: root.context.tryUnlock()
                Connections { target: root.context; function onCurrentTextChanged() { passwordBox.text = root.context.currentText; } }
            }
            IconButton { size: 38; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } symbol: "arrow_forward"; ink: "white"; visible: passwordBox.text !== ""; colBackground: Appearance.colors.colPrimary; onClicked: if (!root.context.unlockInProgress) root.context.tryUnlock() }
        }
    }

    ChargeFace { anchors.fill: parent }
}
