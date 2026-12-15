import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: root

    property color iconColor: Theme.timerOrange
    property color trackColor: Qt.rgba(1, 1, 1, 0.16)
    property real iconSize: 20
    property real strokeWidth: 2.0
    property real progress: 1.0
    property bool showTrack: false

    readonly property real u: iconSize / 24.0
    readonly property real clampedProgress: Math.max(0.0, Math.min(1.0, progress))

    property real animatedProgress: clampedProgress
    Behavior on animatedProgress {
        NumberAnimation {
            duration: Theme.scaledDuration(180)
            easing.type: Easing.OutCubic
        }
    }

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // SF-Symbol style 6/8 (270-deg open-bottom) circular ring + centered upward-right gauge needle
    Shape {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Optional subtle 270-deg background track (used when showing live Countdown progress)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.showTrack ? root.trackColor : "transparent"
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 12.0 * root.u
                radiusX: 8.6 * root.u
                radiusY: 8.6 * root.u
                startAngle: 135
                sweepAngle: 270
                moveToStart: true
            }
        }

        // Active 6/8 circular ring stroke (starts at 7:30 = 135 deg, sweeps clockwise 270 deg to 4:30 = 45 deg)
        ShapePath {
            fillColor: "transparent"
            strokeColor: (!root.showTrack || root.animatedProgress > 0.004)
                ? root.iconColor
                : "transparent"
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 12.0 * root.u
                radiusX: 8.6 * root.u
                radiusY: 8.6 * root.u
                startAngle: 135
                sweepAngle: root.showTrack
                    ? Math.max(0.5, root.animatedProgress * 270.0)
                    : 270.0
                moveToStart: true
            }
        }

        // Centered gauge needle pointing cleanly upward-right (-45 deg / 1:30)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: Math.max(1.5, root.strokeWidth * 0.92)
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 12.0 * root.u
            startY: 12.0 * root.u

            PathLine {
                x: 16.35 * root.u
                y: 7.65 * root.u
            }
        }

        // Solid center pivot cap
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 12.0 * root.u
                radiusX: 1.7 * root.u
                radiusY: 1.7 * root.u
                startAngle: 0
                sweepAngle: 360
                moveToStart: true
            }
        }
    }
}
