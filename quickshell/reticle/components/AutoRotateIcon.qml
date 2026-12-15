import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: root

    property color iconColor: Theme.toggleActiveBlue
    property real iconSize: 20
    property real strokeWidth: 2.0

    readonly property real u: iconSize / 24.0

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // SF-Symbol style Auto-Rotate vector: circular orientation sweep + centered device frame
    Shape {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Outer circular sweep arc (open on top-right for crisp arrowhead)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 12.0 * root.u
                radiusX: 8.2 * root.u
                radiusY: 8.2 * root.u
                startAngle: -15
                sweepAngle: 300
                moveToStart: true
            }
        }

        // Precision chevron arrowhead at end of arc
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 11.4 * root.u
            startY: 1.9 * root.u

            PathLine { x: 14.4 * root.u; y: 4.15 * root.u }
            PathLine { x: 11.4 * root.u; y: 6.4 * root.u }
        }

        // Solid centered screen/tablet glyph
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            // Rounded rectangle: x=[9.2, 14.8], y=[8.2, 15.8], r=1.4
            startX: 10.6 * root.u
            startY: 8.2 * root.u

            PathLine { x: 13.4 * root.u; y: 8.2 * root.u }
            PathArc {
                x: 14.8 * root.u; y: 9.6 * root.u
                radiusX: 1.4 * root.u; radiusY: 1.4 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 14.8 * root.u; y: 14.4 * root.u }
            PathArc {
                x: 13.4 * root.u; y: 15.8 * root.u
                radiusX: 1.4 * root.u; radiusY: 1.4 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 10.6 * root.u; y: 15.8 * root.u }
            PathArc {
                x: 9.2 * root.u; y: 14.4 * root.u
                radiusX: 1.4 * root.u; radiusY: 1.4 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 9.2 * root.u; y: 9.6 * root.u }
            PathArc {
                x: 10.6 * root.u; y: 8.2 * root.u
                radiusX: 1.4 * root.u; radiusY: 1.4 * root.u
                direction: PathArc.Clockwise
            }
        }
    }
}
