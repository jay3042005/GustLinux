import QtQuick
import qs
import qs.modules.common

// A switch for one option of the config.
SwitchBox {
    id: root
    property string path
    property var on: true
    property var off: false
    readonly property var current: path.split(".").reduce((o, k) => o[k], Config.options)
    checked: current === on
    onToggled: Ui.set(path, current === on ? off : on)
}
