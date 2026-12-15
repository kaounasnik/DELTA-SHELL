import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: ring

    property real value: 0.0
    property color accentColor: Theme.positive
    property color trackColor: Qt.rgba(1, 1, 1, 0.14)
    property real strokeWidth: 2.5
    // 0 = continuous ring; > 0 = discrete evenly-spaced arc segments with crisp gaps
    property int segments: 0

    property real animatedValue: Math.max(0.0, Math.min(1.0, value))
    Behavior on animatedValue {
        NumberAnimation {
            duration: Theme.scaledDuration(180)
            easing.type: Easing.OutCubic
        }
    }

    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real radius: Math.max(1, (Math.min(width, height) - strokeWidth) / 2)

    implicitWidth: Theme.islandMinimalSize
    implicitHeight: Theme.islandMinimalSize

    // Continuous ring mode (segments <= 0)
    Shape {
        id: continuousShape
        visible: ring.segments <= 0
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: ring.trackColor
            strokeWidth: ring.strokeWidth
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.cx
                centerY: ring.cy
                radiusX: ring.radius
                radiusY: ring.radius
                startAngle: -90
                sweepAngle: 360
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: ring.animatedValue > 0.002 ? ring.accentColor : "transparent"
            strokeWidth: ring.strokeWidth
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: ring.cx
                centerY: ring.cy
                radiusX: ring.radius
                radiusY: ring.radius
                startAngle: -90
                sweepAngle: Math.min(359.9, ring.animatedValue * 360)
            }
        }
    }

    // Segmented arc mode (segments > 0 — crisp visible separation for 4-segment Wi-Fi ring)
    Repeater {
        model: ring.segments > 0 ? ring.segments : 0

        delegate: Shape {
            id: segShape

            required property int index

            readonly property real stepDeg: 360.0 / Math.max(1, ring.segments)
            readonly property real gapDeg: Math.min(24.0, stepDeg * 0.28)
            readonly property real arcSpan: Math.max(1.0, stepDeg - gapDeg)
            readonly property real segStart: -90.0 + (index * stepDeg) + (gapDeg / 2.0)
            readonly property real segFill: Math.max(0.0, Math.min(1.0, ring.animatedValue * ring.segments - index))

            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "transparent"
                strokeColor: ring.trackColor
                strokeWidth: ring.strokeWidth
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: ring.cx
                    centerY: ring.cy
                    radiusX: ring.radius
                    radiusY: ring.radius
                    startAngle: segShape.segStart
                    sweepAngle: segShape.arcSpan
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: segShape.segFill > 0.02 ? ring.accentColor : "transparent"
                strokeWidth: ring.strokeWidth
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: ring.cx
                    centerY: ring.cy
                    radiusX: ring.radius
                    radiusY: ring.radius
                    startAngle: segShape.segStart
                    sweepAngle: segShape.segFill > 0.02 ? (segShape.arcSpan * segShape.segFill) : 0.01
                }
            }
        }
    }
}
