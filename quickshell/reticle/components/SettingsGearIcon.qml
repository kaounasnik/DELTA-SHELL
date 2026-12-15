import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: root

    property color iconColor: "#AEAEB2"
    property real iconSize: 21

    readonly property real u: iconSize / 24.0

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // Crisp Apple SF-Symbol inspired 8-tooth precision gear on a 24x24 artboard
    Shape {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Precision central gear ring
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.55 * root.u
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 12.0 * root.u
                radiusX: 5.5 * root.u
                radiusY: 5.5 * root.u
                startAngle: 0
                sweepAngle: 360
            }
        }

        // 8 symmetrical radial gear teeth (0, 45, 90, 135, 180, 225, 270, 315 deg)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.55 * root.u
            capStyle: ShapePath.RoundCap

            startX: 12.0 * root.u; startY: 5.8 * root.u
            PathLine { x: 12.0 * root.u; y: 3.1 * root.u }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.55 * root.u
            capStyle: ShapePath.RoundCap

            startX: 12.0 * root.u; startY: 18.2 * root.u
            PathLine { x: 12.0 * root.u; y: 20.9 * root.u }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.55 * root.u
            capStyle: ShapePath.RoundCap

            startX: 18.2 * root.u; startY: 12.0 * root.u
            PathLine { x: 20.9 * root.u; y: 12.0 * root.u }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.55 * root.u
            capStyle: ShapePath.RoundCap

            startX: 5.8 * root.u; startY: 12.0 * root.u
            PathLine { x: 3.1 * root.u; y: 12.0 * root.u }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.55 * root.u
            capStyle: ShapePath.RoundCap

            startX: 16.38 * root.u; startY: 7.62 * root.u
            PathLine { x: 18.29 * root.u; y: 5.71 * root.u }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.55 * root.u
            capStyle: ShapePath.RoundCap

            startX: 16.38 * root.u; startY: 16.38 * root.u
            PathLine { x: 18.29 * root.u; y: 18.29 * root.u }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.55 * root.u
            capStyle: ShapePath.RoundCap

            startX: 7.62 * root.u; startY: 16.38 * root.u
            PathLine { x: 5.71 * root.u; y: 18.29 * root.u }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.55 * root.u
            capStyle: ShapePath.RoundCap

            startX: 7.62 * root.u; startY: 7.62 * root.u
            PathLine { x: 5.71 * root.u; y: 5.71 * root.u }
        }
    }
}
