import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.widgets

// Shows a login after the phone's password. sudo checks the password, nothing is kept.
Column {
    id: root
    property string app
    property string label: "Show login"
    property var rows: []
    property string fault: ""
    property bool asking: false
    function clear() { rows = []; fault = ""; asking = false; word.text = ""; }
    onAppChanged: clear()
    onVisibleChanged: if (!visible) clear()
    width: parent.width
    spacing: 8
    GelButton {
        visible: !root.asking && !root.rows.length
        width: parent.width; implicitHeight: 42; radius: 21
        colBackground: Appearance.m3colors.m3surfaceContainerHigh
        onClicked: { root.asking = true; word.forceActiveFocus(); }
        Item { anchors.fill: parent; StyledText { anchors.centerIn: parent; text: root.label; color: Appearance.colors.colPrimary; font.weight: Font.DemiBold } }
    }
    Rectangle {
        visible: root.asking
        width: parent.width; height: 48; radius: 24
        color: Appearance.m3colors.m3surfaceContainerHigh
        TextInput {
            id: word
            anchors { fill: parent; leftMargin: 18; rightMargin: 54 }
            verticalAlignment: Text.AlignVCenter
            echoMode: TextInput.Password
            color: Appearance.m3colors.m3onSurface; selectionColor: Appearance.colors.colPrimary
            font { family: Appearance.font.family.main; pixelSize: Appearance.font.pixelSize.normal }
            inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
            clip: true
            TapHandler { gesturePolicy: TapHandler.DragThreshold; onTapped: Ui.keyboard("show") }
            onActiveFocusChanged: if (activeFocus) Ui.keyboard("show")
            onAccepted: if (text && !ask.running) { focus = false; Ui.keyboard("hide"); root.fault = ""; ask.stdinEnabled = true; ask.running = true; }
            StyledText { anchors.verticalCenter: parent.verticalCenter; visible: !word.text; text: "Password of the phone"; color: Appearance.colors.colSubtext }
        }
        IconButton { size: 38; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } symbol: "arrow_forward"; colBackground: "transparent"; onClicked: word.accepted() }
    }
    Repeater {
        model: root.rows
        Rectangle {
            id: line
            required property var modelData
            width: root.width; height: value.height + 22; radius: 20
            color: Appearance.m3colors.m3surfaceContainerHigh
            StyledText { id: value; x: 14; y: 11; width: parent.width - 60; wrapMode: Text.WrapAnywhere; text: (line.modelData[0] ? line.modelData[0] + ": " : "") + line.modelData[1]; color: Appearance.m3colors.m3onSurface }
            IconButton { size: 38; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } symbol: "content_copy"; colBackground: "transparent"; onClicked: { Quickshell.clipboardText = line.modelData[1]; symbol = "check"; } }
        }
    }
    Note { visible: root.fault !== ""; text: root.fault; color: Appearance.colors.colError }
    Process {
        id: ask
        property string wrong
        command: ["sudo", "-S", "-k", "-p", "", "/usr/local/bin/phone-server", "login", root.app]
        onStarted: { wrong = ""; write(word.text + "\n"); stdinEnabled = false; word.text = ""; }
        stdout: StdioCollector { onStreamFinished: { try { root.rows = JSON.parse(text); root.asking = false; } catch (e) {} } }
        stderr: StdioCollector { onStreamFinished: ask.wrong = text.trim() }
        onExited: code => { if (code !== 0) root.fault = /password|sorry/i.test(wrong) || !wrong ? "That password is not right." : wrong; }
    }
}
