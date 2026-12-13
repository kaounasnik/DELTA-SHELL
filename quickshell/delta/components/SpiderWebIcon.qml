import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property real iconSize: 18
    property color iconColor: "#39D353"
    property real strokeWidth: 1.55

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    Shape {
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: root.iconSize / 24.0
        transformOrigin: Item.Center
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // 3 diameter spokes forming the 6 radial spiderweb threads
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 12.0; startY: 2.4
            PathLine { x: 12.0; y: 21.6 }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 20.31; startY: 7.2
            PathLine { x: 3.69; y: 16.8 }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 20.31; startY: 16.8
            PathLine { x: 3.69; y: 7.2 }
        }

        // Outer scalloped hexagonal silk ring
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 12.0; startY: 2.4
            PathQuad { controlX: 15.6; controlY: 5.8; x: 20.31; y: 7.2 }
            PathQuad { controlX: 19.2; controlY: 12.0; x: 20.31; y: 16.8 }
            PathQuad { controlX: 15.6; controlY: 18.2; x: 12.0; y: 21.6 }
            PathQuad { controlX: 8.4; controlY: 18.2; x: 3.69; y: 16.8 }
            PathQuad { controlX: 4.8; controlY: 12.0; x: 3.69; y: 7.2 }
            PathQuad { controlX: 8.4; controlY: 5.8; x: 12.0; y: 2.4 }
        }

        // Inner concentric silk ring
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth * 0.92
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 12.0; startY: 7.2
            PathQuad { controlX: 13.8; controlY: 8.9; x: 16.16; y: 9.6 }
            PathQuad { controlX: 15.6; controlY: 12.0; x: 16.16; y: 14.4 }
            PathQuad { controlX: 13.8; controlY: 15.1; x: 12.0; y: 16.8 }
            PathQuad { controlX: 10.2; controlY: 15.1; x: 7.84; y: 14.4 }
            PathQuad { controlX: 8.4; controlY: 12.0; x: 7.84; y: 9.6 }
            PathQuad { controlX: 10.2; controlY: 8.9; x: 12.0; y: 7.2 }
        }
    }
}
