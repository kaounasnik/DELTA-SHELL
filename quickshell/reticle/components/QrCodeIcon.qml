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

    // Crisp vector QR code glyph: 3 corner finder squares + inner finder dots + data modules
    Shape {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Top-Left Finder Square (3..10, 3..10)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 1.75 * root.u
            joinStyle: ShapePath.RoundJoin

            startX: 3.0 * root.u; startY: 3.0 * root.u
            PathLine { x: 10.0 * root.u; y: 3.0 * root.u }
            PathLine { x: 10.0 * root.u; y: 10.0 * root.u }
            PathLine { x: 3.0 * root.u; y: 10.0 * root.u }
            PathLine { x: 3.0 * root.u; y: 3.0 * root.u }
        }

        // Top-Left Inner Finder Dot
        ShapePath {
            fillColor: root.secondaryColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: 5.3 * root.u; startY: 5.3 * root.u
            PathLine { x: 7.7 * root.u; y: 5.3 * root.u }
            PathLine { x: 7.7 * root.u; y: 7.7 * root.u }
            PathLine { x: 5.3 * root.u; y: 7.7 * root.u }
            PathLine { x: 5.3 * root.u; y: 5.3 * root.u }
        }

        // Top-Right Finder Square (14..21, 3..10)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 1.75 * root.u
            joinStyle: ShapePath.RoundJoin

            startX: 14.0 * root.u; startY: 3.0 * root.u
            PathLine { x: 21.0 * root.u; y: 3.0 * root.u }
            PathLine { x: 21.0 * root.u; y: 10.0 * root.u }
            PathLine { x: 14.0 * root.u; y: 10.0 * root.u }
            PathLine { x: 14.0 * root.u; y: 3.0 * root.u }
        }

        // Top-Right Inner Finder Dot
        ShapePath {
            fillColor: root.secondaryColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: 16.3 * root.u; startY: 5.3 * root.u
            PathLine { x: 18.7 * root.u; y: 5.3 * root.u }
            PathLine { x: 18.7 * root.u; y: 7.7 * root.u }
            PathLine { x: 16.3 * root.u; y: 7.7 * root.u }
            PathLine { x: 16.3 * root.u; y: 5.3 * root.u }
        }

        // Bottom-Left Finder Square (3..10, 14..21)
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: 1.75 * root.u
            joinStyle: ShapePath.RoundJoin

            startX: 3.0 * root.u; startY: 14.0 * root.u
            PathLine { x: 10.0 * root.u; y: 14.0 * root.u }
            PathLine { x: 10.0 * root.u; y: 21.0 * root.u }
            PathLine { x: 3.0 * root.u; y: 21.0 * root.u }
            PathLine { x: 3.0 * root.u; y: 14.0 * root.u }
        }

        // Bottom-Left Inner Finder Dot
        ShapePath {
            fillColor: root.secondaryColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: 5.3 * root.u; startY: 16.3 * root.u
            PathLine { x: 7.7 * root.u; y: 16.3 * root.u }
            PathLine { x: 7.7 * root.u; y: 18.7 * root.u }
            PathLine { x: 5.3 * root.u; y: 18.7 * root.u }
            PathLine { x: 5.3 * root.u; y: 16.3 * root.u }
        }

        // Bottom-Right Data Matrix Modules (5 crisp modules)
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: 13.8 * root.u; startY: 13.8 * root.u
            PathLine { x: 16.1 * root.u; y: 13.8 * root.u }
            PathLine { x: 16.1 * root.u; y: 16.1 * root.u }
            PathLine { x: 13.8 * root.u; y: 16.1 * root.u }
            PathLine { x: 13.8 * root.u; y: 13.8 * root.u }
        }

        ShapePath {
            fillColor: root.secondaryColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: 18.8 * root.u; startY: 13.8 * root.u
            PathLine { x: 21.1 * root.u; y: 13.8 * root.u }
            PathLine { x: 21.1 * root.u; y: 16.1 * root.u }
            PathLine { x: 18.8 * root.u; y: 16.1 * root.u }
            PathLine { x: 18.8 * root.u; y: 13.8 * root.u }
        }

        ShapePath {
            fillColor: root.secondaryColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: 16.3 * root.u; startY: 16.3 * root.u
            PathLine { x: 18.6 * root.u; y: 16.3 * root.u }
            PathLine { x: 18.6 * root.u; y: 18.6 * root.u }
            PathLine { x: 16.3 * root.u; y: 18.6 * root.u }
            PathLine { x: 16.3 * root.u; y: 16.3 * root.u }
        }

        ShapePath {
            fillColor: root.secondaryColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: 13.8 * root.u; startY: 18.8 * root.u
            PathLine { x: 16.1 * root.u; y: 18.8 * root.u }
            PathLine { x: 16.1 * root.u; y: 21.1 * root.u }
            PathLine { x: 13.8 * root.u; y: 21.1 * root.u }
            PathLine { x: 13.8 * root.u; y: 18.8 * root.u }
        }

        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: 18.8 * root.u; startY: 18.8 * root.u
            PathLine { x: 21.1 * root.u; y: 18.8 * root.u }
            PathLine { x: 21.1 * root.u; y: 21.1 * root.u }
            PathLine { x: 18.8 * root.u; y: 21.1 * root.u }
            PathLine { x: 18.8 * root.u; y: 18.8 * root.u }
        }
    }
}
