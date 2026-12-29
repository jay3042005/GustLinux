import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.widgets

// A field to write in; it grows with the text up to five lines.
Rectangle {
    id: root
    property alias text: edit.text
    property alias hints: edit.inputMethodHints
    property string hint
    property bool single: false
    property real pad: 14       // room at the right for a button
    signal accepted()
    function take() { edit.forceActiveFocus(); show(); }
    function leave() { edit.focus = false; Quickshell.execDetached(["phone-keyboard", "hide"]); }
    function show() { Quickshell.execDetached(["phone-keyboard", "show"]); }
    height: Math.min(118, Math.max(42, edit.contentHeight + 20)); radius: 21
    color: Appearance.m3colors.m3surfaceContainerHigh
    Flickable {
        id: view
        anchors { fill: parent; leftMargin: 16; rightMargin: root.pad; topMargin: 10; bottomMargin: 10 }
        contentHeight: edit.contentHeight
        clip: true
        interactive: contentHeight > height + 1
        TextEdit {
            id: edit
            width: view.width; height: Math.max(view.height, contentHeight)
            wrapMode: root.single ? TextEdit.NoWrap : TextEdit.Wrap
            color: Appearance.m3colors.m3onSurface; selectionColor: Appearance.colors.colPrimary
            font { family: Appearance.font.family.main; pixelSize: Appearance.font.pixelSize.normal }
            onCursorRectangleChanged: { const r = cursorRectangle; if (r.y < view.contentY) view.contentY = r.y; else if (r.y + r.height > view.contentY + view.height) view.contentY = r.y + r.height - view.height; }
            onActiveFocusChanged: if (activeFocus) root.show()
            Keys.onReturnPressed: e => { if (root.single) root.accepted(); else e.accepted = false; }
            StyledText { visible: !edit.text && !edit.preeditText; text: root.hint; color: Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.normal }
        }
    }
    TapHandler { onTapped: root.take() }
}
