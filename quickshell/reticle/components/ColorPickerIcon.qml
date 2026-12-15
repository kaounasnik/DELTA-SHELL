import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: root

    property color iconColor: Theme.neutral
    property real iconSize: 20
    property real strokeWidth: 1.9

    readonly property real u: iconSize / 24.0

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // SF-Symbol style Pipette / Eyedropper vector on a 24x24 symmetric 45-deg diagonal (x + y = 24)
    Shape {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Solid rounded squeeze bulb (top-right)
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 13.3 * root.u
            startY: 7.3 * root.u

            PathLine { x: 16.1 * root.u; y: 4.5 * root.u }
            PathArc {
                x: 19.5 * root.u
                y: 7.9 * root.u
                radiusX: 2.42 * root.u
                radiusY: 2.42 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 16.7 * root.u; y: 10.7 * root.u }
            PathLine { x: 13.3 * root.u; y: 7.3 * root.u }
        }

        // Crisp perpendicular collar flange
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: (root.strokeWidth + 0.25) * root.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 12.0 * root.u
            startY: 6.0 * root.u

            PathLine { x: 18.0 * root.u; y: 12.0 * root.u }
        }

        // Tapered glass pipette barrel + fine dropper tip (bottom-left)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth * root.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 13.6 * root.u
            startY: 7.6 * root.u

            PathLine { x: 6.7 * root.u; y: 14.5 * root.u }
            PathLine { x: 4.1 * root.u; y: 19.9 * root.u }
            PathLine { x: 9.5 * root.u; y: 17.3 * root.u }
            PathLine { x: 16.4 * root.u; y: 10.4 * root.u }
        }
    }
}
