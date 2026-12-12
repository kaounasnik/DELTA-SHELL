import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: root

    // Supported kinds: "poweroff" | "reboot" | "suspend" | "lock"
    property string kind: "poweroff"
    property color iconColor: Theme.neutral
    property real iconSize: 22
    property real strokeWidth: 1.9

    readonly property real u: iconSize / 24.0

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // 1. Power Off — IEC 5009 open ring + top vertical stem (optically centered)
    Shape {
        visible: root.kind === "poweroff"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 12.6 * root.u
                radiusX: 7.5 * root.u
                radiusY: 7.5 * root.u
                startAngle: -54
                sweepAngle: 288
                moveToStart: true
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            startX: 12.0 * root.u
            startY: 3.6 * root.u

            PathLine {
                x: 12.0 * root.u
                y: 11.4 * root.u
            }
        }
    }

    // 2. Restart — Clockwise circular sweep with precision chevron arrowhead
    Shape {
        visible: root.kind === "reboot"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 12.0 * root.u
                radiusX: 7.4 * root.u
                radiusY: 7.4 * root.u
                startAngle: 25
                sweepAngle: 300
                moveToStart: true
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 14.36 * root.u
            startY: 6.91 * root.u

            PathLine {
                x: 18.06 * root.u
                y: 7.76 * root.u
            }
            PathLine {
                x: 18.52 * root.u
                y: 3.99 * root.u
            }
        }
    }

    // 3. Sleep — Dual-arc solid crescent half-moon (optically shifted for visual center of mass)
    Shape {
        visible: root.kind === "suspend"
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

            startX: 10.34 * root.u
            startY: 4.54 * root.u

            PathArc {
                x: 19.86 * root.u
                y: 14.06 * root.u
                radiusX: 7.6 * root.u
                radiusY: 7.6 * root.u
                useLargeArc: true
                direction: PathArc.Counterclockwise
            }

            PathArc {
                x: 10.34 * root.u
                y: 4.54 * root.u
                radiusX: 6.8 * root.u
                radiusY: 6.8 * root.u
                useLargeArc: false
                direction: PathArc.Clockwise
            }
        }
    }

    // 4. Lock — Precision rounded padlock body, semicircular shackle, minimal keyhole stem
    Shape {
        visible: root.kind === "lock"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Rounded solid lock body: x=[5.2, 18.8], y=[11.0, 20.0], r=2.4
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 7.6 * root.u
            startY: 11.0 * root.u

            PathLine { x: 16.4 * root.u; y: 11.0 * root.u }
            PathArc {
                x: 18.8 * root.u; y: 13.4 * root.u
                radiusX: 2.4 * root.u; radiusY: 2.4 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 18.8 * root.u; y: 17.6 * root.u }
            PathArc {
                x: 16.4 * root.u; y: 20.0 * root.u
                radiusX: 2.4 * root.u; radiusY: 2.4 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 7.6 * root.u; y: 20.0 * root.u }
            PathArc {
                x: 5.2 * root.u; y: 17.6 * root.u
                radiusX: 2.4 * root.u; radiusY: 2.4 * root.u
                direction: PathArc.Clockwise
            }
            PathLine { x: 5.2 * root.u; y: 13.4 * root.u }
            PathArc {
                x: 7.6 * root.u; y: 11.0 * root.u
                radiusX: 2.4 * root.u; radiusY: 2.4 * root.u
                direction: PathArc.Clockwise
            }
        }

        // Semicircular shackle arch: x=[8.2, 15.8], top=4.0, base=11.0
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.iconColor
            strokeWidth: root.strokeWidth
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            startX: 8.2 * root.u
            startY: 11.0 * root.u

            PathLine { x: 8.2 * root.u; y: 7.8 * root.u }
            PathArc {
                x: 15.8 * root.u; y: 7.8 * root.u
                radiusX: 3.8 * root.u; radiusY: 3.8 * root.u
                useLargeArc: false
                direction: PathArc.Clockwise
            }
            PathLine { x: 15.8 * root.u; y: 11.0 * root.u }
        }
    }
}
