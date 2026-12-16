import QtQuick
import QtQuick.Shapes

Item {
    id: iconRoot

    property real iconSize: 21
    property color iconColor: "#F5F5F7"
    property color secondaryColor: "#64D2FF"
    readonly property real s: iconSize / 22.0

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Top-left viewfinder bracket
        ShapePath {
            strokeColor: iconRoot.iconColor
            strokeWidth: 2.1 * iconRoot.s
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 3.2 * iconRoot.s; startY: 7.5 * iconRoot.s
            PathLine { x: 3.2 * iconRoot.s; y: 4.5 * iconRoot.s }
            PathArc { x: 4.5 * iconRoot.s; y: 3.2 * iconRoot.s; radiusX: 1.3 * iconRoot.s; radiusY: 1.3 * iconRoot.s }
            PathLine { x: 7.5 * iconRoot.s; y: 3.2 * iconRoot.s }
        }
        // Top-right viewfinder bracket
        ShapePath {
            strokeColor: iconRoot.iconColor
            strokeWidth: 2.1 * iconRoot.s
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 14.5 * iconRoot.s; startY: 3.2 * iconRoot.s
            PathLine { x: 17.5 * iconRoot.s; y: 3.2 * iconRoot.s }
            PathArc { x: 18.8 * iconRoot.s; y: 4.5 * iconRoot.s; radiusX: 1.3 * iconRoot.s; radiusY: 1.3 * iconRoot.s }
            PathLine { x: 18.8 * iconRoot.s; y: 7.5 * iconRoot.s }
        }
        // Bottom-left viewfinder bracket
        ShapePath {
            strokeColor: iconRoot.iconColor
            strokeWidth: 2.1 * iconRoot.s
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 3.2 * iconRoot.s; startY: 14.5 * iconRoot.s
            PathLine { x: 3.2 * iconRoot.s; y: 17.5 * iconRoot.s }
            PathArc { x: 4.5 * iconRoot.s; y: 18.8 * iconRoot.s; radiusX: 1.3 * iconRoot.s; radiusY: 1.3 * iconRoot.s; direction: PathArc.Counterclockwise }
            PathLine { x: 7.5 * iconRoot.s; y: 18.8 * iconRoot.s }
        }
        // Bottom-right viewfinder bracket
        ShapePath {
            strokeColor: iconRoot.iconColor
            strokeWidth: 2.1 * iconRoot.s
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 14.5 * iconRoot.s; startY: 18.8 * iconRoot.s
            PathLine { x: 17.5 * iconRoot.s; y: 18.8 * iconRoot.s }
            PathArc { x: 18.8 * iconRoot.s; y: 17.5 * iconRoot.s; radiusX: 1.3 * iconRoot.s; radiusY: 1.3 * iconRoot.s; direction: PathArc.Counterclockwise }
            PathLine { x: 18.8 * iconRoot.s; y: 14.5 * iconRoot.s }
        }

        // Center optical shutter ring
        ShapePath {
            strokeColor: iconRoot.secondaryColor
            strokeWidth: 2.0 * iconRoot.s
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: 11.0 * iconRoot.s; centerY: 11.0 * iconRoot.s
                radiusX: 3.2 * iconRoot.s; radiusY: 3.2 * iconRoot.s
                startAngle: 0; sweepAngle: 360
            }
        }
    }
}
