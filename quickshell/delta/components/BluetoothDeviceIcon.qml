import QtQuick
import QtQuick.Shapes

Item {
    id: root

    // Supported types: earbuds | headphones | speaker | mouse | keyboard | gamepad | phone | computer | generic
    property string deviceType: "generic"
    property real iconSize: 20
    property color iconColor: "#C7C7CC"

    readonly property real u: iconSize / 24.0
    readonly property string resolvedType: {
        switch (deviceType) {
        case "earbuds":
        case "headphones":
        case "speaker":
        case "mouse":
        case "keyboard":
        case "gamepad":
        case "phone":
        case "computer":
            return deviceType;
        default:
            return "generic";
        }
    }

    // Subtle internal contrast tones derived from iconColor so dimmed/bright states stay cohesive
    readonly property color secondaryColor: Qt.rgba(
        iconColor.r * 0.84,
        iconColor.g * 0.84,
        iconColor.b * 0.86,
        iconColor.a
    )
    readonly property color recessColor: Qt.rgba(0.07, 0.07, 0.09, Math.min(1.0, iconColor.a * 0.82))

    implicitWidth: iconSize
    implicitHeight: iconSize
    width: iconSize
    height: iconSize

    // =========================================================================
    // 1. EARBUDS (AirPods-style dual acoustic heads + tapered stems)
    // =========================================================================
    Shape {
        visible: root.resolvedType === "earbuds"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Left earbud stem (subtle secondary grey)
        ShapePath {
            fillColor: root.secondaryColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 5.55 * root.u
            startY: 10.6 * root.u
            PathLine { x: 7.75 * root.u; y: 10.6 * root.u }
            PathLine { x: 7.45 * root.u; y: 18.6 * root.u }
            PathQuad { controlX: 7.4 * root.u; controlY: 19.6 * root.u; x: 6.5 * root.u; y: 19.6 * root.u }
            PathQuad { controlX: 5.6 * root.u; controlY: 19.6 * root.u; x: 5.55 * root.u; y: 18.6 * root.u }
            PathLine { x: 5.55 * root.u; y: 10.6 * root.u }
        }

        // Left earbud head
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 6.4 * root.u
            startY: 4.8 * root.u
            PathQuad { controlX: 10.6 * root.u; controlY: 4.8 * root.u; x: 10.6 * root.u; y: 8.1 * root.u }
            PathQuad { controlX: 10.6 * root.u; controlY: 11.4 * root.u; x: 7.4 * root.u; y: 11.4 * root.u }
            PathLine { x: 5.8 * root.u; y: 11.4 * root.u }
            PathQuad { controlX: 3.4 * root.u; controlY: 11.4 * root.u; x: 3.4 * root.u; y: 8.1 * root.u }
            PathQuad { controlX: 3.4 * root.u; controlY: 4.8 * root.u; x: 6.4 * root.u; y: 4.8 * root.u }
        }

        // Left acoustic vent dot
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.55 * root.u
            capStyle: ShapePath.RoundCap
            startX: 8.35 * root.u
            startY: 7.45 * root.u
            PathLine { x: 8.35 * root.u; y: 8.75 * root.u }
        }

        // Right earbud stem
        ShapePath {
            fillColor: root.secondaryColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 16.25 * root.u
            startY: 10.6 * root.u
            PathLine { x: 18.45 * root.u; y: 10.6 * root.u }
            PathLine { x: 18.45 * root.u; y: 18.6 * root.u }
            PathQuad { controlX: 18.4 * root.u; controlY: 19.6 * root.u; x: 17.5 * root.u; y: 19.6 * root.u }
            PathQuad { controlX: 16.6 * root.u; controlY: 19.6 * root.u; x: 16.55 * root.u; y: 18.6 * root.u }
            PathLine { x: 16.25 * root.u; y: 10.6 * root.u }
        }

        // Right earbud head
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 17.6 * root.u
            startY: 4.8 * root.u
            PathQuad { controlX: 20.6 * root.u; controlY: 4.8 * root.u; x: 20.6 * root.u; y: 8.1 * root.u }
            PathQuad { controlX: 20.6 * root.u; controlY: 11.4 * root.u; x: 18.2 * root.u; y: 11.4 * root.u }
            PathLine { x: 16.6 * root.u; y: 11.4 * root.u }
            PathQuad { controlX: 13.4 * root.u; controlY: 11.4 * root.u; x: 13.4 * root.u; y: 8.1 * root.u }
            PathQuad { controlX: 13.4 * root.u; controlY: 4.8 * root.u; x: 17.6 * root.u; y: 4.8 * root.u }
        }

        // Right acoustic vent dot
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.55 * root.u
            capStyle: ShapePath.RoundCap
            startX: 15.65 * root.u
            startY: 7.45 * root.u
            PathLine { x: 15.65 * root.u; y: 8.75 * root.u }
        }
    }

    // =========================================================================
    // 2. HEADPHONES (Over-ear arched headband + rounded pill earcups)
    // =========================================================================
    Shape {
        visible: root.resolvedType === "headphones"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Over-ear headband arch
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.secondaryColor
            strokeWidth: 2.15 * root.u
            capStyle: ShapePath.RoundCap

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 12.6 * root.u
                radiusX: 7.9 * root.u
                radiusY: 8.1 * root.u
                startAngle: 178
                sweepAngle: 184
            }
        }

        // Left earcup
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 5.0 * root.u
            startY: 11.8 * root.u
            PathQuad { controlX: 7.35 * root.u; controlY: 11.8 * root.u; x: 7.35 * root.u; y: 14.0 * root.u }
            PathLine { x: 7.35 * root.u; y: 17.5 * root.u }
            PathQuad { controlX: 7.35 * root.u; controlY: 19.7 * root.u; x: 5.0 * root.u; y: 19.7 * root.u }
            PathQuad { controlX: 2.65 * root.u; controlY: 19.7 * root.u; x: 2.65 * root.u; y: 17.5 * root.u }
            PathLine { x: 2.65 * root.u; y: 14.0 * root.u }
            PathQuad { controlX: 2.65 * root.u; controlY: 11.8 * root.u; x: 5.0 * root.u; y: 11.8 * root.u }
        }

        // Left inner cushion highlight
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.0 * root.u
            capStyle: ShapePath.RoundCap
            startX: 6.35 * root.u
            startY: 13.7 * root.u
            PathLine { x: 6.35 * root.u; y: 17.8 * root.u }
        }

        // Right earcup
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 19.0 * root.u
            startY: 11.8 * root.u
            PathQuad { controlX: 21.35 * root.u; controlY: 11.8 * root.u; x: 21.35 * root.u; y: 14.0 * root.u }
            PathLine { x: 21.35 * root.u; y: 17.5 * root.u }
            PathQuad { controlX: 21.35 * root.u; controlY: 19.7 * root.u; x: 19.0 * root.u; y: 19.7 * root.u }
            PathQuad { controlX: 16.65 * root.u; controlY: 19.7 * root.u; x: 16.65 * root.u; y: 17.5 * root.u }
            PathLine { x: 16.65 * root.u; y: 14.0 * root.u }
            PathQuad { controlX: 16.65 * root.u; controlY: 11.8 * root.u; x: 19.0 * root.u; y: 11.8 * root.u }
        }

        // Right inner cushion highlight
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.0 * root.u
            capStyle: ShapePath.RoundCap
            startX: 17.65 * root.u
            startY: 13.7 * root.u
            PathLine { x: 17.65 * root.u; y: 17.8 * root.u }
        }
    }

    // =========================================================================
    // 3. SPEAKER (Minimal rounded speaker cylinder with subtle driver dots)
    // =========================================================================
    Shape {
        visible: root.resolvedType === "speaker"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Rounded cylinder body
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 9.2 * root.u
            startY: 2.6 * root.u
            PathLine { x: 14.8 * root.u; y: 2.6 * root.u }
            PathQuad { controlX: 17.8 * root.u; controlY: 2.6 * root.u; x: 17.8 * root.u; y: 5.6 * root.u }
            PathLine { x: 17.8 * root.u; y: 18.4 * root.u }
            PathQuad { controlX: 17.8 * root.u; controlY: 21.4 * root.u; x: 14.8 * root.u; y: 21.4 * root.u }
            PathLine { x: 9.2 * root.u; y: 21.4 * root.u }
            PathQuad { controlX: 6.2 * root.u; controlY: 21.4 * root.u; x: 6.2 * root.u; y: 18.4 * root.u }
            PathLine { x: 6.2 * root.u; y: 5.6 * root.u }
            PathQuad { controlX: 6.2 * root.u; controlY: 2.6 * root.u; x: 9.2 * root.u; y: 2.6 * root.u }
        }

        // Top tweeter dot
        ShapePath {
            fillColor: root.recessColor
            strokeColor: "transparent"
            strokeWidth: 0

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 7.4 * root.u
                radiusX: 1.45 * root.u
                radiusY: 1.45 * root.u
                startAngle: 0
                sweepAngle: 360
            }
        }

        // Main lower woofer cone ring
        ShapePath {
            fillColor: root.recessColor
            strokeColor: "transparent"
            strokeWidth: 0

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 14.9 * root.u
                radiusX: 3.35 * root.u
                radiusY: 3.35 * root.u
                startAngle: 0
                sweepAngle: 360
            }
        }

        // Center woofer dust cap
        ShapePath {
            fillColor: root.secondaryColor
            strokeColor: "transparent"
            strokeWidth: 0

            PathAngleArc {
                centerX: 12.0 * root.u
                centerY: 14.9 * root.u
                radiusX: 1.35 * root.u
                radiusY: 1.35 * root.u
                startAngle: 0
                sweepAngle: 360
            }
        }
    }

    // =========================================================================
    // 4. MOUSE (Minimalist curved mouse with crisp center scroll line)
    // =========================================================================
    Shape {
        visible: root.resolvedType === "mouse"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Ergonomic pill-oval mouse body
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 12.0 * root.u
            startY: 2.5 * root.u
            PathQuad { controlX: 17.6 * root.u; controlY: 2.5 * root.u; x: 17.6 * root.u; y: 8.6 * root.u }
            PathLine { x: 17.6 * root.u; y: 15.2 * root.u }
            PathQuad { controlX: 17.6 * root.u; controlY: 21.5 * root.u; x: 12.0 * root.u; y: 21.5 * root.u }
            PathQuad { controlX: 6.4 * root.u; controlY: 21.5 * root.u; x: 6.4 * root.u; y: 15.2 * root.u }
            PathLine { x: 6.4 * root.u; y: 8.6 * root.u }
            PathQuad { controlX: 6.4 * root.u; controlY: 2.5 * root.u; x: 12.0 * root.u; y: 2.5 * root.u }
        }

        // Crisp center scroll wheel line
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.85 * root.u
            capStyle: ShapePath.RoundCap
            startX: 12.0 * root.u
            startY: 6.2 * root.u
            PathLine { x: 12.0 * root.u; y: 10.3 * root.u }
        }
    }

    // =========================================================================
    // 5. KEYBOARD (Compact rounded keyboard outline with subtle key rows)
    // =========================================================================
    Shape {
        visible: root.resolvedType === "keyboard"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Compact keyboard chassis
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 4.8 * root.u
            startY: 6.1 * root.u
            PathLine { x: 19.2 * root.u; y: 6.1 * root.u }
            PathQuad { controlX: 21.8 * root.u; controlY: 6.1 * root.u; x: 21.8 * root.u; y: 8.7 * root.u }
            PathLine { x: 21.8 * root.u; y: 15.3 * root.u }
            PathQuad { controlX: 21.8 * root.u; controlY: 17.9 * root.u; x: 19.2 * root.u; y: 17.9 * root.u }
            PathLine { x: 4.8 * root.u; y: 17.9 * root.u }
            PathQuad { controlX: 2.2 * root.u; controlY: 17.9 * root.u; x: 2.2 * root.u; y: 15.3 * root.u }
            PathLine { x: 2.2 * root.u; y: 8.7 * root.u }
            PathQuad { controlX: 2.2 * root.u; controlY: 6.1 * root.u; x: 4.8 * root.u; y: 6.1 * root.u }
        }

        // Top key row
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.55 * root.u
            capStyle: ShapePath.RoundCap
            startX: 5.1 * root.u; startY: 9.2 * root.u
            PathLine { x: 6.4 * root.u; y: 9.2 * root.u }
            PathMove { x: 8.6 * root.u; y: 9.2 * root.u }
            PathLine { x: 9.9 * root.u; y: 9.2 * root.u }
            PathMove { x: 12.0 * root.u; y: 9.2 * root.u }
            PathLine { x: 13.3 * root.u; y: 9.2 * root.u }
            PathMove { x: 15.4 * root.u; y: 9.2 * root.u }
            PathLine { x: 18.9 * root.u; y: 9.2 * root.u }
        }

        // Middle key row
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.55 * root.u
            capStyle: ShapePath.RoundCap
            startX: 5.1 * root.u; startY: 12.0 * root.u
            PathLine { x: 7.4 * root.u; y: 12.0 * root.u }
            PathMove { x: 9.6 * root.u; y: 12.0 * root.u }
            PathLine { x: 11.4 * root.u; y: 12.0 * root.u }
            PathMove { x: 13.6 * root.u; y: 12.0 * root.u }
            PathLine { x: 15.4 * root.u; y: 12.0 * root.u }
            PathMove { x: 17.6 * root.u; y: 12.0 * root.u }
            PathLine { x: 18.9 * root.u; y: 12.0 * root.u }
        }

        // Bottom spacebar row
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.55 * root.u
            capStyle: ShapePath.RoundCap
            startX: 5.1 * root.u; startY: 14.8 * root.u
            PathLine { x: 6.4 * root.u; y: 14.8 * root.u }
            PathMove { x: 8.6 * root.u; y: 14.8 * root.u }
            PathLine { x: 15.4 * root.u; y: 14.8 * root.u }
            PathMove { x: 17.6 * root.u; y: 14.8 * root.u }
            PathLine { x: 18.9 * root.u; y: 14.8 * root.u }
        }
    }

    // =========================================================================
    // 6. GAMEPAD (Clean ergonomic controller silhouette + D-pad & action dots)
    // =========================================================================
    Shape {
        visible: root.resolvedType === "gamepad"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Controller body with ergonomic twin grips
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 7.6 * root.u
            startY: 6.7 * root.u
            PathLine { x: 16.4 * root.u; y: 6.7 * root.u }
            PathQuad { controlX: 19.6 * root.u; controlY: 6.7 * root.u; x: 20.6 * root.u; y: 10.1 * root.u }
            PathLine { x: 21.5 * root.u; y: 15.1 * root.u }
            PathQuad { controlX: 21.9 * root.u; controlY: 18.0 * root.u; x: 19.4 * root.u; y: 18.1 * root.u }
            PathQuad { controlX: 17.9 * root.u; controlY: 18.1 * root.u; x: 16.8 * root.u; y: 16.4 * root.u }
            PathLine { x: 15.5 * root.u; y: 14.5 * root.u }
            PathLine { x: 8.5 * root.u; y: 14.5 * root.u }
            PathLine { x: 7.2 * root.u; y: 16.4 * root.u }
            PathQuad { controlX: 6.1 * root.u; controlY: 18.1 * root.u; x: 4.6 * root.u; y: 18.1 * root.u }
            PathQuad { controlX: 2.1 * root.u; controlY: 18.0 * root.u; x: 2.5 * root.u; y: 15.1 * root.u }
            PathLine { x: 3.4 * root.u; y: 10.1 * root.u }
            PathQuad { controlX: 4.4 * root.u; controlY: 6.7 * root.u; x: 7.6 * root.u; y: 6.7 * root.u }
        }

        // Left D-pad cross
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.55 * root.u
            capStyle: ShapePath.RoundCap
            startX: 7.6 * root.u; startY: 9.2 * root.u
            PathLine { x: 7.6 * root.u; y: 12.6 * root.u }
            PathMove { x: 5.9 * root.u; y: 10.9 * root.u }
            PathLine { x: 9.3 * root.u; y: 10.9 * root.u }
        }

        // Right action buttons (two clean offset dots)
        ShapePath {
            fillColor: root.recessColor
            strokeColor: "transparent"
            strokeWidth: 0

            PathAngleArc {
                centerX: 15.2 * root.u
                centerY: 10.0 * root.u
                radiusX: 1.05 * root.u
                radiusY: 1.05 * root.u
                startAngle: 0
                sweepAngle: 360
            }
        }

        ShapePath {
            fillColor: root.recessColor
            strokeColor: "transparent"
            strokeWidth: 0

            PathAngleArc {
                centerX: 17.4 * root.u
                centerY: 11.7 * root.u
                radiusX: 1.05 * root.u
                radiusY: 1.05 * root.u
                startAngle: 0
                sweepAngle: 360
            }
        }
    }

    // =========================================================================
    // 7. PHONE (Sleek smartphone silhouette with Dynamic Island & home bar)
    // =========================================================================
    Shape {
        visible: root.resolvedType === "phone"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Smartphone body
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 9.0 * root.u
            startY: 2.5 * root.u
            PathLine { x: 15.0 * root.u; y: 2.5 * root.u }
            PathQuad { controlX: 17.6 * root.u; controlY: 2.5 * root.u; x: 17.6 * root.u; y: 5.1 * root.u }
            PathLine { x: 17.6 * root.u; y: 18.9 * root.u }
            PathQuad { controlX: 17.6 * root.u; controlY: 21.5 * root.u; x: 15.0 * root.u; y: 21.5 * root.u }
            PathLine { x: 9.0 * root.u; y: 21.5 * root.u }
            PathQuad { controlX: 6.4 * root.u; controlY: 21.5 * root.u; x: 6.4 * root.u; y: 18.9 * root.u }
            PathLine { x: 6.4 * root.u; y: 5.1 * root.u }
            PathQuad { controlX: 6.4 * root.u; controlY: 2.5 * root.u; x: 9.0 * root.u; y: 2.5 * root.u }
        }

        // Top Dynamic Island pill
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.45 * root.u
            capStyle: ShapePath.RoundCap
            startX: 10.4 * root.u
            startY: 5.0 * root.u
            PathLine { x: 13.6 * root.u; y: 5.0 * root.u }
        }

        // Subtle home indicator bar
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.25 * root.u
            capStyle: ShapePath.RoundCap
            startX: 9.9 * root.u
            startY: 19.2 * root.u
            PathLine { x: 14.1 * root.u; y: 19.2 * root.u }
        }
    }

    // =========================================================================
    // 8. COMPUTER (Minimal laptop silhouette — display + tapered base deck)
    // =========================================================================
    Shape {
        visible: root.resolvedType === "computer"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Laptop display bezel
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 6.0 * root.u
            startY: 4.8 * root.u
            PathLine { x: 18.0 * root.u; y: 4.8 * root.u }
            PathQuad { controlX: 19.8 * root.u; controlY: 4.8 * root.u; x: 19.8 * root.u; y: 6.6 * root.u }
            PathLine { x: 19.8 * root.u; y: 15.6 * root.u }
            PathLine { x: 4.2 * root.u; y: 15.6 * root.u }
            PathLine { x: 4.2 * root.u; y: 6.6 * root.u }
            PathQuad { controlX: 4.2 * root.u; controlY: 4.8 * root.u; x: 6.0 * root.u; y: 4.8 * root.u }
        }

        // Recessed display screen area
        ShapePath {
            fillColor: root.recessColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 6.4 * root.u
            startY: 6.4 * root.u
            PathLine { x: 17.6 * root.u; y: 6.4 * root.u }
            PathQuad { controlX: 18.2 * root.u; controlY: 6.4 * root.u; x: 18.2 * root.u; y: 7.0 * root.u }
            PathLine { x: 18.2 * root.u; y: 14.1 * root.u }
            PathLine { x: 5.8 * root.u; y: 14.1 * root.u }
            PathLine { x: 5.8 * root.u; y: 7.0 * root.u }
            PathQuad { controlX: 5.8 * root.u; controlY: 6.4 * root.u; x: 6.4 * root.u; y: 6.4 * root.u }
        }

        // Sleek wider laptop base deck
        ShapePath {
            fillColor: root.secondaryColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 3.1 * root.u
            startY: 16.8 * root.u
            PathLine { x: 20.9 * root.u; y: 16.8 * root.u }
            PathQuad { controlX: 22.0 * root.u; controlY: 16.8 * root.u; x: 22.0 * root.u; y: 17.9 * root.u }
            PathQuad { controlX: 22.0 * root.u; controlY: 19.0 * root.u; x: 20.6 * root.u; y: 19.0 * root.u }
            PathLine { x: 3.4 * root.u; y: 19.0 * root.u }
            PathQuad { controlX: 2.0 * root.u; controlY: 19.0 * root.u; x: 2.0 * root.u; y: 17.9 * root.u }
            PathQuad { controlX: 2.0 * root.u; controlY: 16.8 * root.u; x: 3.1 * root.u; y: 16.8 * root.u }
        }
    }

    // =========================================================================
    // 9. GENERIC (Clean rounded Bluetooth device squircle with carved rune)
    // =========================================================================
    Shape {
        visible: root.resolvedType === "generic"
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Rounded squircle hardware badge
        ShapePath {
            fillColor: root.iconColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 8.6 * root.u
            startY: 3.4 * root.u
            PathLine { x: 15.4 * root.u; y: 3.4 * root.u }
            PathQuad { controlX: 20.6 * root.u; controlY: 3.4 * root.u; x: 20.6 * root.u; y: 8.6 * root.u }
            PathLine { x: 20.6 * root.u; y: 15.4 * root.u }
            PathQuad { controlX: 20.6 * root.u; controlY: 20.6 * root.u; x: 15.4 * root.u; y: 20.6 * root.u }
            PathLine { x: 8.6 * root.u; y: 20.6 * root.u }
            PathQuad { controlX: 3.4 * root.u; controlY: 20.6 * root.u; x: 3.4 * root.u; y: 15.4 * root.u }
            PathLine { x: 3.4 * root.u; y: 8.6 * root.u }
            PathQuad { controlX: 3.4 * root.u; controlY: 3.4 * root.u; x: 8.6 * root.u; y: 3.4 * root.u }
        }

        // Crisp internal Bluetooth rune
        ShapePath {
            fillColor: "transparent"
            strokeColor: root.recessColor
            strokeWidth: 1.75 * root.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 8.9 * root.u
            startY: 9.2 * root.u
            PathLine { x: 15.0 * root.u; y: 14.6 * root.u }
            PathLine { x: 11.9 * root.u; y: 17.5 * root.u }
            PathLine { x: 11.9 * root.u; y: 6.5 * root.u }
            PathLine { x: 15.0 * root.u; y: 9.4 * root.u }
            PathLine { x: 8.9 * root.u; y: 14.8 * root.u }
        }
    }
}
