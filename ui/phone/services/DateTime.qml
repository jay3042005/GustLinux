pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

Singleton {
    property var clock: SystemClock { id: clock; precision: Config.options.time.secondPrecision ? SystemClock.Seconds : SystemClock.Minutes }
    readonly property string time: Qt.locale().toString(clock.date, Config.options.time.format)
    readonly property string shortTime: time.replace(/ ?[AP]M$/i, "") // status bar and lock screen
    readonly property string longDate: Qt.locale().toString(clock.date, Config.options.time.dateFormat)
    readonly property int hour24: clock.date.getHours()
    readonly property string hourStr: time.split(":")[0]
    readonly property string minuteStr: Qt.locale().toString(clock.date, "mm")
    readonly property string digitH0: hourStr.charAt(0)
    readonly property string digitH1: hourStr.charAt(1)
    readonly property string digitM0: minuteStr.charAt(0)
    readonly property string digitM1: minuteStr.charAt(1)
}
