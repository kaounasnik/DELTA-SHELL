import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: caffeineIcon

    property real iconSize: 18
    property bool active: false
    property bool animated: true
    property color activeColor: Theme.caffeineAmber
    property color inactiveColor: "#8E8E93"

    property color currentColor: active ? activeColor : inactiveColor
    Behavior on currentColor {
        ColorAnimation {
            duration: Theme.scaledDuration(180)
            easing.type: Easing.OutCubic
        }
    }

    property real steamShift: 0.0
    property real steamAlpha: 0.92

    implicitWidth: iconSize
    implicitHeight: iconSize

    // Lightweight steam oscillation strictly while visible & active (0% CPU when off or hidden)
    SequentialAnimation {
        id: steamAnim
        running: caffeineIcon.visible && caffeineIcon.active && caffeineIcon.animated
        loops: Animation.Infinite

        ParallelAnimation {
            NumberAnimation {
                target: caffeineIcon
                property: "steamShift"
                from: 0.0
                to: -1.6
                duration: 1100
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: caffeineIcon
                property: "steamAlpha"
                from: 0.65
                to: 1.0
                duration: 1100
                easing.type: Easing.InOutSine
            }
        }

        ParallelAnimation {
            NumberAnimation {
                target: caffeineIcon
                property: "steamShift"
                from: -1.6
                to: 0.0
                duration: 1100
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: caffeineIcon
                property: "steamAlpha"
                from: 1.0
                to: 0.65
                duration: 1100
                easing.type: Easing.InOutSine
            }
        }
    }

    Item {
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: caffeineIcon.iconSize / 24.0
        transformOrigin: Item.Center

        // 2 subtle wavy steam wisps above the rim (strictly visible when active)
        Shape {
            id: steamShape
            visible: caffeineIcon.active
            anchors.fill: parent
            y: caffeineIcon.steamShift
            opacity: caffeineIcon.steamAlpha
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Left steam wisp
            ShapePath {
                fillColor: "transparent"
                strokeColor: caffeineIcon.currentColor
                strokeWidth: 1.7
                capStyle: ShapePath.RoundCap

                startX: 8.6
                startY: 7.4
                PathCubic {
                    x: 8.6; y: 2.8
                    control1X: 7.2; control1Y: 5.8
                    control2X: 10.0; control2Y: 4.4
                }
            }

            // Right steam wisp
            ShapePath {
                fillColor: "transparent"
                strokeColor: caffeineIcon.currentColor
                strokeWidth: 1.7
                capStyle: ShapePath.RoundCap

                startX: 12.6
                startY: 7.4
                PathCubic {
                    x: 12.6; y: 2.8
                    control1X: 11.2; control1Y: 5.8
                    control2X: 14.0; control2Y: 4.4
                }
            }
        }

        // Solid Apple-HIG coffee mug silhouette + curved handle
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Mug body (rounded bottom, crisp rim at top)
            ShapePath {
                fillColor: caffeineIcon.currentColor
                strokeColor: "transparent"

                startX: 4.5
                startY: 10.2
                PathQuad { x: 5.5; y: 9.2; controlX: 4.5; controlY: 9.2 }
                PathLine { x: 15.7; y: 9.2 }
                PathQuad { x: 16.7; y: 10.2; controlX: 16.7; controlY: 9.2 }
                PathLine { x: 16.7; y: 15.6 }
                PathCubic {
                    x: 12.4; y: 20.6
                    control1X: 16.7; control1Y: 18.7
                    control2X: 14.9; control2Y: 20.6
                }
                PathLine { x: 8.8; y: 20.6 }
                PathCubic {
                    x: 4.5; y: 15.6
                    control1X: 6.3; control1Y: 20.6
                    control2X: 4.5; control2Y: 18.7
                }
                PathLine { x: 4.5; y: 10.2 }
            }

            // Curved mug handle on the right
            ShapePath {
                fillColor: "transparent"
                strokeColor: caffeineIcon.currentColor
                strokeWidth: 2.15
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                startX: 16.4
                startY: 11.3
                PathLine { x: 18.2; y: 11.3 }
                PathCubic {
                    x: 18.2; y: 16.5
                    control1X: 20.9; control1Y: 11.3
                    control2X: 20.9; control2Y: 16.5
                }
                PathLine { x: 16.1; y: 16.5 }
            }
        }
    }
}
