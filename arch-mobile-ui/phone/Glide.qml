import QtQuick

// Fast start, long soft landing: sheets, pages and panels.
NumberAnimation { duration: 460; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.32, 0.72, 0.0, 1.0, 1, 1] }
