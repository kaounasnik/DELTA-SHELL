import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: root

    property color iconColor: Theme.airplaneOrange
    property real iconSize: 18

    readonly property real u: iconSize / 24.0

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // SF-Symbol style solid Airplane silhouette (pointing right, optically centered in 24x24)
    Shape {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            // Fuselage nose tip (right)
            startX: 21.6 * root.u
            startY: 12.0 * root.u

            // Upper nose curve -> upper fuselage to wing root
            PathQuad {
                controlX: 21.6 * root.u
                controlY: 10.65 * root.u
                x: 19.3 * root.u
                y: 10.65 * root.u
            }
            PathLine { x: 14.35 * root.u; y: 10.65 * root.u }

            // Upper swept delta wing
            PathLine { x: 10.25 * root.u; y: 3.15 * root.u }
            PathQuad {
                controlX: 9.85 * root.u
                controlY: 2.55 * root.u
                x: 9.05 * root.u
                y: 2.55 * root.u
            }
            PathLine { x: 8.15 * root.u; y: 2.55 * root.u }
            PathQuad {
                controlX: 7.55 * root.u
                controlY: 2.55 * root.u
                x: 7.72 * root.u
                y: 3.25 * root.u
            }
            PathLine { x: 9.95 * root.u; y: 10.65 * root.u }

            // Upper rear fuselage to tail fin
            PathLine { x: 5.55 * root.u; y: 10.65 * root.u }
            PathLine { x: 3.85 * root.u; y: 7.75 * root.u }
            PathQuad {
                controlX: 3.60 * root.u
                controlY: 7.35 * root.u
                x: 3.05 * root.u
                y: 7.35 * root.u
            }
            PathLine { x: 2.55 * root.u; y: 7.35 * root.u }
            PathQuad {
                controlX: 2.15 * root.u
                controlY: 7.35 * root.u
                x: 2.25 * root.u
                y: 7.90 * root.u
            }
            PathLine { x: 3.15 * root.u; y: 12.0 * root.u }

            // Lower tail fin
            PathLine { x: 2.25 * root.u; y: 16.10 * root.u }
            PathQuad {
                controlX: 2.15 * root.u
                controlY: 16.65 * root.u
                x: 2.55 * root.u
                y: 16.65 * root.u
            }
            PathLine { x: 3.05 * root.u; y: 16.65 * root.u }
            PathQuad {
                controlX: 3.60 * root.u
                controlY: 16.65 * root.u
                x: 3.85 * root.u
                y: 16.25 * root.u
            }
            PathLine { x: 5.55 * root.u; y: 13.35 * root.u }

            // Lower rear fuselage to lower wing
            PathLine { x: 9.95 * root.u; y: 13.35 * root.u }
            PathLine { x: 7.72 * root.u; y: 20.75 * root.u }
            PathQuad {
                controlX: 7.55 * root.u
                controlY: 21.45 * root.u
                x: 8.15 * root.u
                y: 21.45 * root.u
            }
            PathLine { x: 9.05 * root.u; y: 21.45 * root.u }
            PathQuad {
                controlX: 9.85 * root.u
                controlY: 21.45 * root.u
                x: 10.25 * root.u
                y: 20.85 * root.u
            }
            PathLine { x: 14.35 * root.u; y: 13.35 * root.u }

            // Lower nose curve back to tip
            PathLine { x: 19.3 * root.u; y: 13.35 * root.u }
            PathQuad {
                controlX: 21.6 * root.u
                controlY: 13.35 * root.u
                x: 21.6 * root.u
                y: 12.0 * root.u
            }
        }
    }
}
