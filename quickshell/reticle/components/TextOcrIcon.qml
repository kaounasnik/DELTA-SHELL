import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: root

    property color iconColor: "#AEAEB2"
    property color secondaryColor: "#8E8E93"
    property real iconSize: 21

    readonly property real u: iconSize / 24.0

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // Crisp Apple Live-Text style OCR viewfinder: 4 rounded brackets + 3 text lines
    Shape {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Top-Left scan bracket
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.05 * root.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 3.0 * root.u; startY: 7.6 * root.u
            PathLine { x: 3.0 * root.u; y: 5.6 * root.u }
            PathArc {
                x: 5.6 * root.u
                y: 3.0 * root.u
                radiusX: 2.6 * root.u
                radiusY: 2.6 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 7.6 * root.u; y: 3.0 * root.u }
        }

        // Top-Right scan bracket
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.05 * root.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 16.4 * root.u; startY: 3.0 * root.u
            PathLine { x: 18.4 * root.u; y: 3.0 * root.u }
            PathArc {
                x: 21.0 * root.u
                y: 5.6 * root.u
                radiusX: 2.6 * root.u
                radiusY: 2.6 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 21.0 * root.u; y: 7.6 * root.u }
        }

        // Bottom-Right scan bracket
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.05 * root.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 21.0 * root.u; startY: 16.4 * root.u
            PathLine { x: 21.0 * root.u; y: 18.4 * root.u }
            PathArc {
                x: 18.4 * root.u
                y: 21.0 * root.u
                radiusX: 2.6 * root.u
                radiusY: 2.6 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 16.4 * root.u; y: 21.0 * root.u }
        }

        // Bottom-Left scan bracket
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 2.05 * root.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 7.6 * root.u; startY: 21.0 * root.u
            PathLine { x: 5.6 * root.u; y: 21.0 * root.u }
            PathArc {
                x: 3.0 * root.u
                y: 18.4 * root.u
                radiusX: 2.6 * root.u
                radiusY: 2.6 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 3.0 * root.u; y: 16.4 * root.u }
        }

        // Text line 1 (top)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.secondaryColor
            strokeWidth: 1.95 * root.u
            capStyle: ShapePath.RoundCap

            startX: 7.2 * root.u; startY: 8.4 * root.u
            PathLine { x: 16.8 * root.u; y: 8.4 * root.u }
        }

        // Text line 2 (middle)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.secondaryColor
            strokeWidth: 1.95 * root.u
            capStyle: ShapePath.RoundCap

            startX: 7.2 * root.u; startY: 12.0 * root.u
            PathLine { x: 16.8 * root.u; y: 12.0 * root.u }
        }

        // Text line 3 (bottom, shorter)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.secondaryColor
            strokeWidth: 1.95 * root.u
            capStyle: ShapePath.RoundCap

            startX: 7.2 * root.u; startY: 15.6 * root.u
            PathLine { x: 13.8 * root.u; y: 15.6 * root.u }
        }
    }
}
