import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: sunIcon

    property color accentColor: Theme.brightnessSunIcon

    implicitWidth: 20
    implicitHeight: 20

    // Centered solid sun disc
    Rectangle {
        anchors.centerIn: parent
        width: 7.4
        height: 7.4
        radius: width / 2
        color: sunIcon.accentColor
        antialiasing: true
    }

    // 8 evenly spaced surrounding sun beams
    Shape {
        anchors.centerIn: parent
        width: 20
        height: 20
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // 0 deg (right)
        ShapePath {
            fillColor: "transparent"
            strokeColor: sunIcon.accentColor
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            startX: 15.8; startY: 10.0
            PathLine { x: 18.4; y: 10.0 }
        }

        // 45 deg (bottom-right)
        ShapePath {
            fillColor: "transparent"
            strokeColor: sunIcon.accentColor
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            startX: 14.10; startY: 14.10
            PathLine { x: 15.94; y: 15.94 }
        }

        // 90 deg (bottom)
        ShapePath {
            fillColor: "transparent"
            strokeColor: sunIcon.accentColor
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            startX: 10.0; startY: 15.8
            PathLine { x: 10.0; y: 18.4 }
        }

        // 135 deg (bottom-left)
        ShapePath {
            fillColor: "transparent"
            strokeColor: sunIcon.accentColor
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            startX: 5.90; startY: 14.10
            PathLine { x: 4.06; y: 15.94 }
        }

        // 180 deg (left)
        ShapePath {
            fillColor: "transparent"
            strokeColor: sunIcon.accentColor
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            startX: 4.2; startY: 10.0
            PathLine { x: 1.6; y: 10.0 }
        }

        // 225 deg (top-left)
        ShapePath {
            fillColor: "transparent"
            strokeColor: sunIcon.accentColor
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            startX: 5.90; startY: 5.90
            PathLine { x: 4.06; y: 4.06 }
        }

        // 270 deg (top)
        ShapePath {
            fillColor: "transparent"
            strokeColor: sunIcon.accentColor
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            startX: 10.0; startY: 4.2
            PathLine { x: 10.0; y: 1.6 }
        }

        // 315 deg (top-right)
        ShapePath {
            fillColor: "transparent"
            strokeColor: sunIcon.accentColor
            strokeWidth: 1.7
            capStyle: ShapePath.RoundCap
            startX: 14.10; startY: 5.90
            PathLine { x: 15.94; y: 4.06 }
        }
    }
}
