import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: fanGlyph

    property real iconSize: 20
    property color iconColor: Theme.fanYellow
    property bool spinning: false
    property int percent: 0

    // Angular velocity scaled smoothly to fan usage % (~95 deg/s idle spin up to ~720 deg/s at 100%)
    readonly property real degPerSec: 95.0 + (Math.max(0, Math.min(100, percent)) / 100.0) * 625.0

    implicitWidth: iconSize
    implicitHeight: iconSize

    // Smooth GPU-driven rotation strictly while visible & spinning (0% CPU when 0 RPM or hidden)
    FrameAnimation {
        id: spinAnim
        running: fanGlyph.visible && fanGlyph.spinning
        onTriggered: {
            rotor.rotation = (rotor.rotation + fanGlyph.degPerSec * frameTime) % 360.0;
        }
    }

    Item {
        id: rotor
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: fanGlyph.iconSize / 24.0
        transformOrigin: Item.Center

        // 5 curved turbine blades spaced symmetrically at 72° intervals
        Repeater {
            model: 5

            delegate: Shape {
                required property int index

                anchors.fill: parent
                rotation: index * 72
                transformOrigin: Item.Center
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true

                ShapePath {
                    fillColor: fanGlyph.iconColor
                    strokeColor: "transparent"

                    // Sleek swept Apple-HIG turbine blade curving clockwise from center hub
                    startX: 12.0
                    startY: 9.6
                    PathCubic {
                        x: 15.8; y: 3.1
                        control1X: 10.6; control1Y: 5.5
                        control2X: 12.6; control2Y: 2.3
                    }
                    PathCubic {
                        x: 15.2; y: 9.8
                        control1X: 18.8; control1Y: 3.9
                        control2X: 17.8; control2Y: 7.8
                    }
                    PathLine { x: 12.0; y: 9.6 }
                }
            }
        }

        // Solid center hub
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: fanGlyph.iconColor
                strokeColor: "transparent"

                PathAngleArc {
                    centerX: 12.0
                    centerY: 12.0
                    radiusX: 3.1
                    radiusY: 3.1
                    startAngle: 0
                    sweepAngle: 360
                }
            }

            // Crisp dark micro-axle detail inside hub
            ShapePath {
                fillColor: "#000000"
                strokeColor: "transparent"

                PathAngleArc {
                    centerX: 12.0
                    centerY: 12.0
                    radiusX: 1.05
                    radiusY: 1.05
                    startAngle: 0
                    sweepAngle: 360
                }
            }
        }
    }
}
