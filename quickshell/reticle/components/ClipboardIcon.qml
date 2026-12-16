import QtQuick
import QtQuick.Shapes

Item {
    id: iconRoot

    property real iconSize: 21
    property color iconColor: "#F5F5F7"
    property color secondaryColor: "#8E8E93"
    readonly property real s: iconSize / 22.0

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Clipboard board body
        ShapePath {
            strokeColor: iconRoot.iconColor
            strokeWidth: 2.0 * iconRoot.s
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 7.4 * iconRoot.s; startY: 4.5 * iconRoot.s
            PathLine { x: 5.5 * iconRoot.s; y: 4.5 * iconRoot.s }
            PathArc {
                x: 3.8 * iconRoot.s; y: 6.2 * iconRoot.s
                radiusX: 1.7 * iconRoot.s; radiusY: 1.7 * iconRoot.s
                direction: PathArc.Counterclockwise
            }
            PathLine { x: 3.8 * iconRoot.s; y: 18.2 * iconRoot.s }
            PathArc {
                x: 5.5 * iconRoot.s; y: 19.9 * iconRoot.s
                radiusX: 1.7 * iconRoot.s; radiusY: 1.7 * iconRoot.s
                direction: PathArc.Counterclockwise
            }
            PathLine { x: 16.5 * iconRoot.s; y: 19.9 * iconRoot.s }
            PathArc {
                x: 18.2 * iconRoot.s; y: 18.2 * iconRoot.s
                radiusX: 1.7 * iconRoot.s; radiusY: 1.7 * iconRoot.s
                direction: PathArc.Counterclockwise
            }
            PathLine { x: 18.2 * iconRoot.s; y: 6.2 * iconRoot.s }
            PathArc {
                x: 16.5 * iconRoot.s; y: 4.5 * iconRoot.s
                radiusX: 1.7 * iconRoot.s; radiusY: 1.7 * iconRoot.s
                direction: PathArc.Counterclockwise
            }
            PathLine { x: 14.6 * iconRoot.s; y: 4.5 * iconRoot.s }
        }

        // Top clasp
        ShapePath {
            strokeColor: iconRoot.iconColor
            strokeWidth: 1.9 * iconRoot.s
            fillColor: iconRoot.iconColor
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 8.6 * iconRoot.s; startY: 2.6 * iconRoot.s
            PathLine { x: 13.4 * iconRoot.s; y: 2.6 * iconRoot.s }
            PathArc { x: 14.5 * iconRoot.s; y: 3.7 * iconRoot.s; radiusX: 1.1 * iconRoot.s; radiusY: 1.1 * iconRoot.s }
            PathLine { x: 14.5 * iconRoot.s; y: 5.2 * iconRoot.s }
            PathArc { x: 13.4 * iconRoot.s; y: 6.3 * iconRoot.s; radiusX: 1.1 * iconRoot.s; radiusY: 1.1 * iconRoot.s }
            PathLine { x: 8.6 * iconRoot.s; y: 6.3 * iconRoot.s }
            PathArc { x: 7.5 * iconRoot.s; y: 5.2 * iconRoot.s; radiusX: 1.1 * iconRoot.s; radiusY: 1.1 * iconRoot.s }
            PathLine { x: 7.5 * iconRoot.s; y: 3.7 * iconRoot.s }
            PathArc { x: 8.6 * iconRoot.s; y: 2.6 * iconRoot.s; radiusX: 1.1 * iconRoot.s; radiusY: 1.1 * iconRoot.s }
        }

        // Crisp text preview lines inside clipboard
        ShapePath {
            strokeColor: iconRoot.secondaryColor
            strokeWidth: 1.8 * iconRoot.s
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            startX: 7.5 * iconRoot.s; startY: 11.2 * iconRoot.s
            PathLine { x: 14.5 * iconRoot.s; y: 11.2 * iconRoot.s }
        }
        ShapePath {
            strokeColor: iconRoot.secondaryColor
            strokeWidth: 1.8 * iconRoot.s
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            startX: 7.5 * iconRoot.s; startY: 15.0 * iconRoot.s
            PathLine { x: 12.2 * iconRoot.s; y: 15.0 * iconRoot.s }
        }
    }
}
