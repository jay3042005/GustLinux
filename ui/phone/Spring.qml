import QtQuick

// A short bounce. Qt's SpringAnimation moves in steps of 16 ms, which stutters on a 90 Hz screen.
NumberAnimation { duration: 420; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.30, 1.42, 0.48, 1.0, 1, 1] }
