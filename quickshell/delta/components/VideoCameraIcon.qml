import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: root

    property color iconColor: Theme.positive
    property real iconSize: 20

    readonly property real u: iconSize / 24.0

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // SF-Symbol style solid Video Camera vector (rounded body + tapered lens cone)
    Shape {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Rounded solid camera body: x=[2.0, 15.6], y=[6.2, 17.8], r=2.6
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: 4.6 * root.u
            startY: 6.2 * root.u

            PathLine { x: 13.0 * root.u; y: 6.2 * root.u }
            PathArc {
                x: 15.6 * root.u; y: 8.8 * root.u
                radiusX: 2.6 * root.u; radiusY: 2.6 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 15.6 * root.u; y: 15.2 * root.u }
            PathArc {
                x: 13.0 * root.u; y: 17.8 * root.u
                radiusX: 2.6 * root.u; radiusY: 2.6 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 4.6 * root.u; y: 17.8 * root.u }
            PathArc {
                x: 2.0 * root.u; y: 15.2 * root.u
                radiusX: 2.6 * root.u; radiusY: 2.6 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 2.0 * root.u; y: 8.8 * root.u }
            PathArc {
                x: 4.6 * root.u; y: 6.2 * root.u
                radiusX: 2.6 * root.u; radiusY: 2.6 * root.u
                direction: PathArc.Clockwise
            }
        }

        // Solid right-side video lens cone with soft rounded tips
        ShapePath {
            fillColor: root.iconColor
            strokeColor: root.iconColor
            strokeWidth: 1.4 * root.u
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap

            startX: 17.2 * root.u
            startY: 10.2 * root.u
            PathLine { x: 21.3 * root.u; y: 7.7 * root.u }
            PathLine { x: 21.3 * root.u; y: 16.3 * root.u }
            PathLine { x: 17.2 * root.u; y: 13.8 * root.u }
            PathLine { x: 17.2 * root.u; y: 10.2 * root.u }
        }
    }
}
