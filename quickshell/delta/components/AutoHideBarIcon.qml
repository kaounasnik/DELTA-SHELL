import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: root

    property color iconColor: Theme.toggleActiveBlue
    property real iconSize: 21
    property real strokeWidth: 2.1
    property bool active: false

    readonly property real u: iconSize / 24.0

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // Top Dynamic Island capsule bar silhouette (tucks gently upward when Auto-Hide is active)
    Shape {
        id: topBarPillShape
        width: root.iconSize
        height: root.iconSize
        x: 0
        y: root.active ? (-0.7 * root.u) : (0.5 * root.u)
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        Behavior on y {
            NumberAnimation {
                duration: Theme.scaledDuration(220)
                easing.type: Easing.OutExpo
            }
        }

        // Solid rounded top pill capsule: x=[3.2, 20.8], y=[4.2, 8.6], r=2.2
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0

            startX: 5.4 * root.u
            startY: 4.2 * root.u

            PathLine { x: 18.6 * root.u; y: 4.2 * root.u }
            PathArc {
                x: 18.6 * root.u
                y: 8.6 * root.u
                radiusX: 2.2 * root.u
                radiusY: 2.2 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 5.4 * root.u; y: 8.6 * root.u }
            PathArc {
                x: 5.4 * root.u
                y: 4.2 * root.u
                radiusX: 2.2 * root.u
                radiusY: 2.2 * root.u
                direction: PathArc.Clockwise
            }
        }
    }

    // Crisp upward/downward hide arrow centered beneath the top pill
    Item {
        id: arrowGroup
        width: 12.0 * root.u
        height: 10.0 * root.u
        x: (root.iconSize - width) * 0.5
        y: (root.active ? 10.8 : 11.6) * root.u
        transformOrigin: Item.Center
        rotation: root.active ? 0 : 180

        Behavior on rotation {
            NumberAnimation {
                duration: Theme.scaledDuration(220)
                easing.type: Easing.OutExpo
            }
        }

        Behavior on y {
            NumberAnimation {
                duration: Theme.scaledDuration(220)
                easing.type: Easing.OutExpo
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Vertical stem
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.iconColor
                strokeWidth: root.strokeWidth
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                startX: 6.0 * root.u
                startY: 1.8 * root.u
                PathLine { x: 6.0 * root.u; y: 8.8 * root.u }
            }

            // Upward chevron head (rotates smoothly to downward when inactive)
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.iconColor
                strokeWidth: root.strokeWidth
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                startX: 2.0 * root.u
                startY: 5.3 * root.u
                PathLine { x: 6.0 * root.u; y: 1.4 * root.u }
                PathLine { x: 10.0 * root.u; y: 5.3 * root.u }
            }
        }
    }
}
