import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: kbdIcon

    property color accentColor: Theme.kbdBacklightIcon

    implicitWidth: 20
    implicitHeight: 20

    Shape {
        anchors.centerIn: parent
        width: 20
        height: 20
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Horizontal keyboard deck bar at bottom
        ShapePath {
            fillColor: "transparent"
            strokeColor: kbdIcon.accentColor
            strokeWidth: 1.8
            capStyle: ShapePath.RoundCap
            startX: 3.0; startY: 14.5
            PathLine { x: 17.0; y: 14.5 }
        }

        // Ray 1 (-64 deg)
        ShapePath {
            fillColor: "transparent"
            strokeColor: kbdIcon.accentColor
            strokeWidth: 1.6
            capStyle: ShapePath.RoundCap
            startX: 5.2; startY: 11.4
            PathLine { x: 2.6; y: 9.8 }
        }

        // Ray 2 (-32 deg)
        ShapePath {
            fillColor: "transparent"
            strokeColor: kbdIcon.accentColor
            strokeWidth: 1.6
            capStyle: ShapePath.RoundCap
            startX: 7.4; startY: 9.4
            PathLine { x: 5.8; y: 6.8 }
        }

        // Ray 3 (0 deg center vertical)
        ShapePath {
            fillColor: "transparent"
            strokeColor: kbdIcon.accentColor
            strokeWidth: 1.6
            capStyle: ShapePath.RoundCap
            startX: 10.0; startY: 8.6
            PathLine { x: 10.0; y: 5.4 }
        }

        // Ray 4 (+32 deg)
        ShapePath {
            fillColor: "transparent"
            strokeColor: kbdIcon.accentColor
            strokeWidth: 1.6
            capStyle: ShapePath.RoundCap
            startX: 12.6; startY: 9.4
            PathLine { x: 14.2; y: 6.8 }
        }

        // Ray 5 (+64 deg)
        ShapePath {
            fillColor: "transparent"
            strokeColor: kbdIcon.accentColor
            strokeWidth: 1.6
            capStyle: ShapePath.RoundCap
            startX: 14.8; startY: 11.4
            PathLine { x: 17.4; y: 9.8 }
        }
    }
}
