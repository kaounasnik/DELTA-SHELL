import QtQuick
import QtQuick.Shapes
import "../../core"

// Authentic iOS/macOS Sequoia 24x24 rounded-square colored vector category badges
Rectangle {
    id: badge

    property string kind: "about"
    property int badgeSize: 24
    property bool showBadgeBg: true
    property color customColor: "transparent"
    property color glyphColor: "#FFFFFF"

    readonly property color resolvedBg: {
        if (!showBadgeBg) return "transparent";
        if (customColor !== Qt.rgba(0, 0, 0, 0)) return customColor;
        switch (kind) {
        case "about": return "#5A6577";
        case "wifi": return "#0A84FF";
        case "bluetooth": return "#0A84FF";
        case "islands": return "#5E5CE6";
        case "appearance": return "#AF52DE";
        case "displays": return "#0A84FF";
        case "accessibility": return "#0A84FF";
        case "input": return "#5E5CE6";
        case "tablet-stylus": return "#32ADE6";
        case "audio-defaults": return "#FF375F";
        case "audioMixer": return "#FF375F";
        case "power": return "#30D158";
        case "display": return "#BF5AF2";
        case "default-apps": return "#32ADE6";
        case "app-shortcuts": return "#5856D6";
        case "keybinds": return "#FF9F0A";
        case "language-region": return "#30D158";
        case "browser": return "#0A84FF";
        case "terminal": return "#3A3A44";
        case "fileManager": return "#32ADE6";
        case "editor": return "#5E5CE6";
        case "imageViewer": return "#FF9F0A";
        case "videoPlayer": return "#FF453A";
        case "audioPlayer": return "#FF375F";
        case "pdfViewer": return "#FF6961";
        default: return "#636366";
        }
    }

    readonly property real s: badgeSize * 0.62
    readonly property real u: s / 24.0

    implicitWidth: badgeSize
    implicitHeight: badgeSize
    width: badgeSize
    height: badgeSize
    radius: showBadgeBg ? Math.round(badgeSize * 0.26) : 0
    color: resolvedBg
    antialiasing: true

    // Subtle specular top highlight on rounded-square badges
    Rectangle {
        visible: badge.showBadgeBg
        anchors.fill: parent
        radius: parent.radius
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.16)
        antialiasing: true
    }

    // 1. ABOUT: Sleek laptop silhouette
    Shape {
        visible: badge.kind === "about"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            startX: 4.5 * badge.u; startY: 5.5 * badge.u
            PathLine { x: 19.5 * badge.u; y: 5.5 * badge.u }
            PathLine { x: 19.5 * badge.u; y: 15.8 * badge.u }
            PathLine { x: 4.5 * badge.u; y: 15.8 * badge.u }
            PathLine { x: 4.5 * badge.u; y: 5.5 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.4 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 2.2 * badge.u; startY: 19.2 * badge.u
            PathLine { x: 21.8 * badge.u; y: 19.2 * badge.u }
        }
    }

    // 2. WI-FI: Crisp 3-arc SF Wi-Fi glyph
    Shape {
        visible: badge.kind === "wifi"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.3 * badge.u
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: 12 * badge.u; centerY: 18.8 * badge.u
                radiusX: 13.5 * badge.u; radiusY: 13.5 * badge.u
                startAngle: -134; sweepAngle: 88
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.3 * badge.u
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: 12 * badge.u; centerY: 18.8 * badge.u
                radiusX: 9.0 * badge.u; radiusY: 9.0 * badge.u
                startAngle: -134; sweepAngle: 88
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.3 * badge.u
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: 12 * badge.u; centerY: 18.8 * badge.u
                radiusX: 4.8 * badge.u; radiusY: 4.8 * badge.u
                startAngle: -134; sweepAngle: 88
            }
        }
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            PathAngleArc {
                centerX: 12 * badge.u; centerY: 18.8 * badge.u
                radiusX: 1.9 * badge.u; radiusY: 1.9 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
    }

    // 3. BLUETOOTH: Crisp geometric rune
    Shape {
        visible: badge.kind === "bluetooth"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.25 * badge.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 7.2 * badge.u; startY: 7.4 * badge.u
            PathLine { x: 16.8 * badge.u; y: 16.2 * badge.u }
            PathLine { x: 11.8 * badge.u; y: 20.6 * badge.u }
            PathLine { x: 11.8 * badge.u; y: 3.4 * badge.u }
            PathLine { x: 16.8 * badge.u; y: 7.8 * badge.u }
            PathLine { x: 7.2 * badge.u; y: 16.6 * badge.u }
        }
    }

    // 4. ISLANDS: Dynamic Island capsule with glowing camera/status dot
    Item {
        visible: badge.kind === "islands"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s

        Rectangle {
            anchors.centerIn: parent
            width: Math.round(parent.width * 0.94)
            height: Math.round(parent.height * 0.46)
            radius: height / 2
            color: "#FFFFFF"
            antialiasing: true

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: Math.max(2, Math.round(parent.height * 0.22))
                width: Math.max(3, Math.round(parent.height * 0.44))
                height: width
                radius: width / 2
                color: "#5E5CE6"
                antialiasing: true
            }
        }
    }

    // 4A. APPEARANCE: macOS-style artist paintbrush & palette silhouette
    Shape {
        visible: badge.kind === "appearance"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Diagonal angled brush handle (upper-right to center)
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            startX: 18.6 * badge.u; startY: 3.4 * badge.u
            PathQuad { x: 20.6 * badge.u; y: 5.4 * badge.u; controlX: 20.8 * badge.u; controlY: 3.2 * badge.u }
            PathLine { x: 12.6 * badge.u; y: 13.4 * badge.u }
            PathLine { x: 10.6 * badge.u; y: 11.4 * badge.u }
            PathLine { x: 18.6 * badge.u; y: 3.4 * badge.u }
        }
        // Crisp ferrule band separating handle and brush tip
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 9.8 * badge.u; startY: 12.2 * badge.u
            PathLine { x: 11.8 * badge.u; y: 14.2 * badge.u }
        }
        // Organic teardrop brush bristles (lower-left)
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            startX: 9.2 * badge.u; startY: 13.6 * badge.u
            PathQuad { x: 10.4 * badge.u; y: 18.4 * badge.u; controlX: 11.8 * badge.u; controlY: 15.8 * badge.u }
            PathQuad { x: 3.6 * badge.u; y: 20.0 * badge.u; controlX: 8.2 * badge.u; controlY: 21.2 * badge.u }
            PathQuad { x: 6.2 * badge.u; y: 15.0 * badge.u; controlX: 5.4 * badge.u; controlY: 17.6 * badge.u }
            PathQuad { x: 9.2 * badge.u; y: 13.6 * badge.u; controlX: 7.2 * badge.u; controlY: 13.2 * badge.u }
        }
        // Subtle floating pigment dot (top-left) for visual balance
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            PathAngleArc {
                centerX: 6.4 * badge.u; centerY: 7.2 * badge.u
                radiusX: 1.7 * badge.u; radiusY: 1.7 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
    }

    // 4B. DISPLAY / APPEARANCE & SCALE: Sleek display frame with diagonal scale arrow
    Shape {
        visible: badge.kind === "display"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.1 * badge.u
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            startX: 3.6 * badge.u; startY: 4.8 * badge.u
            PathLine { x: 20.4 * badge.u; y: 4.8 * badge.u }
            PathLine { x: 20.4 * badge.u; y: 16.4 * badge.u }
            PathLine { x: 3.6 * badge.u; y: 16.4 * badge.u }
            PathLine { x: 3.6 * badge.u; y: 4.8 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.1 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 8.6 * badge.u; startY: 20.0 * badge.u
            PathLine { x: 15.4 * badge.u; y: 20.0 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 1.9 * badge.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 12.6 * badge.u; startY: 8.2 * badge.u
            PathLine { x: 16.6 * badge.u; y: 8.2 * badge.u }
            PathLine { x: 16.6 * badge.u; y: 12.2 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 1.9 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 16.4 * badge.u; startY: 8.4 * badge.u
            PathLine { x: 10.6 * badge.u; y: 13.6 * badge.u }
        }
    }

    // 5. DEFAULT APPS: 2x2 rounded app grid
    Item {
        visible: badge.kind === "default-apps"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s

        Grid {
            anchors.centerIn: parent
            columns: 2
            spacing: Math.max(2, Math.round(badge.s * 0.14))

            Repeater {
                model: 4
                Rectangle {
                    width: Math.max(4, Math.round(badge.s * 0.36))
                    height: width
                    radius: Math.max(1.5, width * 0.28)
                    color: badge.glyphColor
                    antialiasing: true
                }
            }
        }
    }

    // 5B. APP SHORTCUTS: Rounded-square app tile with crisp plus badge
    Shape {
        visible: badge.kind === "app-shortcuts"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Rounded app tile body (open top-right corner for the plus badge)
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 11.4 * badge.u; startY: 5.0 * badge.u
            PathLine { x: 6.4 * badge.u; y: 5.0 * badge.u }
            PathQuad { x: 4.2 * badge.u; y: 7.2 * badge.u; controlX: 4.2 * badge.u; controlY: 5.0 * badge.u }
            PathLine { x: 4.2 * badge.u; y: 17.6 * badge.u }
            PathQuad { x: 6.4 * badge.u; y: 19.8 * badge.u; controlX: 4.2 * badge.u; controlY: 19.8 * badge.u }
            PathLine { x: 16.8 * badge.u; y: 19.8 * badge.u }
            PathQuad { x: 19.0 * badge.u; y: 17.6 * badge.u; controlX: 19.0 * badge.u; controlY: 19.8 * badge.u }
            PathLine { x: 19.0 * badge.u; y: 12.6 * badge.u }
        }
        // Subtle solid app glyph mark inside tile
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            startX: 8.6 * badge.u; startY: 10.6 * badge.u
            PathLine { x: 13.6 * badge.u; y: 13.2 * badge.u }
            PathLine { x: 8.6 * badge.u; y: 15.8 * badge.u }
            PathLine { x: 8.6 * badge.u; y: 10.6 * badge.u }
        }
        // Crisp plus in upper-right
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 17.4 * badge.u; startY: 3.4 * badge.u
            PathLine { x: 17.4 * badge.u; y: 9.8 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 14.2 * badge.u; startY: 6.6 * badge.u
            PathLine { x: 20.6 * badge.u; y: 6.6 * badge.u }
        }
    }

    // 5C. KEYBINDS: Authentic Apple Command (⌘) looped-square glyph
    Shape {
        visible: badge.kind === "keybinds"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Center square rails
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            joinStyle: ShapePath.RoundJoin
            startX: 8.6 * badge.u; startY: 8.6 * badge.u
            PathLine { x: 15.4 * badge.u; y: 8.6 * badge.u }
            PathLine { x: 15.4 * badge.u; y: 15.4 * badge.u }
            PathLine { x: 8.6 * badge.u; y: 15.4 * badge.u }
            PathLine { x: 8.6 * badge.u; y: 8.6 * badge.u }
        }
        // Top-left loop
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            startX: 8.6 * badge.u; startY: 8.6 * badge.u
            PathLine { x: 6.2 * badge.u; y: 8.6 * badge.u }
            PathArc { x: 6.2 * badge.u; y: 3.8 * badge.u; radiusX: 2.4 * badge.u; radiusY: 2.4 * badge.u }
            PathArc { x: 8.6 * badge.u; y: 6.2 * badge.u; radiusX: 2.4 * badge.u; radiusY: 2.4 * badge.u }
            PathLine { x: 8.6 * badge.u; y: 8.6 * badge.u }
        }
        // Top-right loop
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            startX: 15.4 * badge.u; startY: 8.6 * badge.u
            PathLine { x: 15.4 * badge.u; y: 6.2 * badge.u }
            PathArc { x: 17.8 * badge.u; y: 3.8 * badge.u; radiusX: 2.4 * badge.u; radiusY: 2.4 * badge.u }
            PathArc { x: 17.8 * badge.u; y: 8.6 * badge.u; radiusX: 2.4 * badge.u; radiusY: 2.4 * badge.u }
            PathLine { x: 15.4 * badge.u; y: 8.6 * badge.u }
        }
        // Bottom-right loop
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            startX: 15.4 * badge.u; startY: 15.4 * badge.u
            PathLine { x: 17.8 * badge.u; y: 15.4 * badge.u }
            PathArc { x: 17.8 * badge.u; y: 20.2 * badge.u; radiusX: 2.4 * badge.u; radiusY: 2.4 * badge.u }
            PathArc { x: 15.4 * badge.u; y: 17.8 * badge.u; radiusX: 2.4 * badge.u; radiusY: 2.4 * badge.u }
            PathLine { x: 15.4 * badge.u; y: 15.4 * badge.u }
        }
        // Bottom-left loop
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            startX: 8.6 * badge.u; startY: 15.4 * badge.u
            PathLine { x: 8.6 * badge.u; y: 17.8 * badge.u }
            PathArc { x: 6.2 * badge.u; y: 20.2 * badge.u; radiusX: 2.4 * badge.u; radiusY: 2.4 * badge.u }
            PathArc { x: 6.2 * badge.u; y: 15.4 * badge.u; radiusX: 2.4 * badge.u; radiusY: 2.4 * badge.u }
            PathLine { x: 8.6 * badge.u; y: 15.4 * badge.u }
        }
    }

    // 6. LANGUAGE & REGION / BROWSER: Crisp globe with meridian & parallel
    Shape {
        visible: badge.kind === "language-region" || badge.kind === "browser"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            PathAngleArc {
                centerX: 12 * badge.u; centerY: 12 * badge.u
                radiusX: 8.6 * badge.u; radiusY: 8.6 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 1.7 * badge.u
            PathAngleArc {
                centerX: 12 * badge.u; centerY: 12 * badge.u
                radiusX: 4.1 * badge.u; radiusY: 8.6 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 1.7 * badge.u
            startX: 3.6 * badge.u; startY: 12 * badge.u
            PathLine { x: 20.4 * badge.u; y: 12 * badge.u }
        }
    }

    // 7. TERMINAL: >_ prompt
    Shape {
        visible: badge.kind === "terminal"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.4 * badge.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 4.5 * badge.u; startY: 6.8 * badge.u
            PathLine { x: 10.2 * badge.u; y: 12.0 * badge.u }
            PathLine { x: 4.5 * badge.u; y: 17.2 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.4 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 12.5 * badge.u; startY: 17.2 * badge.u
            PathLine { x: 19.5 * badge.u; y: 17.2 * badge.u }
        }
    }

    // 8. FILE MANAGER: Solid folder silhouette
    Shape {
        visible: badge.kind === "fileManager"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            startX: 3.2 * badge.u; startY: 6.2 * badge.u
            PathLine { x: 9.6 * badge.u; y: 6.2 * badge.u }
            PathLine { x: 11.4 * badge.u; y: 8.6 * badge.u }
            PathLine { x: 20.8 * badge.u; y: 8.6 * badge.u }
            PathLine { x: 20.8 * badge.u; y: 18.4 * badge.u }
            PathLine { x: 3.2 * badge.u; y: 18.4 * badge.u }
            PathLine { x: 3.2 * badge.u; y: 6.2 * badge.u }
        }
    }

    // 9. EDITOR: Code chevrons </>
    Shape {
        visible: badge.kind === "editor"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 8.5 * badge.u; startY: 7.5 * badge.u
            PathLine { x: 4.0 * badge.u; y: 12.0 * badge.u }
            PathLine { x: 8.5 * badge.u; y: 16.5 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 15.5 * badge.u; startY: 7.5 * badge.u
            PathLine { x: 20.0 * badge.u; y: 12.0 * badge.u }
            PathLine { x: 15.5 * badge.u; y: 16.5 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 13.4 * badge.u; startY: 6.2 * badge.u
            PathLine { x: 10.6 * badge.u; y: 17.8 * badge.u }
        }
    }

    // 10. IMAGE VIEWER: Photo frame with mountain & sun
    Shape {
        visible: badge.kind === "imageViewer"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            joinStyle: ShapePath.RoundJoin
            startX: 3.8 * badge.u; startY: 5.4 * badge.u
            PathLine { x: 20.2 * badge.u; y: 5.4 * badge.u }
            PathLine { x: 20.2 * badge.u; y: 18.6 * badge.u }
            PathLine { x: 3.8 * badge.u; y: 18.6 * badge.u }
            PathLine { x: 3.8 * badge.u; y: 5.4 * badge.u }
        }
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            startX: 5.6 * badge.u; startY: 16.8 * badge.u
            PathLine { x: 10.2 * badge.u; y: 11.4 * badge.u }
            PathLine { x: 13.4 * badge.u; y: 14.4 * badge.u }
            PathLine { x: 16.0 * badge.u; y: 12.2 * badge.u }
            PathLine { x: 18.6 * badge.u; y: 16.8 * badge.u }
            PathLine { x: 5.6 * badge.u; y: 16.8 * badge.u }
        }
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            PathAngleArc {
                centerX: 15.6 * badge.u; centerY: 9.0 * badge.u
                radiusX: 1.5 * badge.u; radiusY: 1.5 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
    }

    // 11. VIDEO PLAYER: Solid play triangle
    Shape {
        visible: badge.kind === "videoPlayer"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: badge.glyphColor
            strokeWidth: 1.8 * badge.u
            joinStyle: ShapePath.RoundJoin
            startX: 8.2 * badge.u; startY: 5.8 * badge.u
            PathLine { x: 18.8 * badge.u; y: 12.0 * badge.u }
            PathLine { x: 8.2 * badge.u; y: 18.2 * badge.u }
            PathLine { x: 8.2 * badge.u; y: 5.8 * badge.u }
        }
    }

    // 12. AUDIO PLAYER: Beamed eighth note
    Shape {
        visible: badge.kind === "audioPlayer"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 9.2 * badge.u; startY: 16.5 * badge.u
            PathLine { x: 9.2 * badge.u; y: 6.4 * badge.u }
            PathLine { x: 18.6 * badge.u; y: 4.6 * badge.u }
            PathLine { x: 18.6 * badge.u; y: 14.8 * badge.u }
        }
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            PathAngleArc {
                centerX: 7.4 * badge.u; centerY: 17.2 * badge.u
                radiusX: 2.6 * badge.u; radiusY: 2.1 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            PathAngleArc {
                centerX: 16.8 * badge.u; centerY: 15.5 * badge.u
                radiusX: 2.6 * badge.u; radiusY: 2.1 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
    }

    // 13. PDF VIEWER: Crisp document sheet
    Shape {
        visible: badge.kind === "pdfViewer"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.1 * badge.u
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            startX: 6.0 * badge.u; startY: 3.6 * badge.u
            PathLine { x: 14.2 * badge.u; y: 3.6 * badge.u }
            PathLine { x: 18.4 * badge.u; y: 7.8 * badge.u }
            PathLine { x: 18.4 * badge.u; y: 20.4 * badge.u }
            PathLine { x: 6.0 * badge.u; y: 20.4 * badge.u }
            PathLine { x: 6.0 * badge.u; y: 3.6 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 1.8 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 9.0 * badge.u; startY: 11.8 * badge.u
            PathLine { x: 15.2 * badge.u; y: 11.8 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 1.8 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 9.0 * badge.u; startY: 15.6 * badge.u
            PathLine { x: 13.8 * badge.u; y: 15.6 * badge.u }
        }
    }

    // 14. POWER: Crisp solid SF-style lightning bolt silhouette
    Shape {
        visible: badge.kind === "power"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            strokeWidth: 0
            startX: 13.6 * badge.u; startY: 2.2 * badge.u
            PathLine { x: 5.2 * badge.u; y: 13.2 * badge.u }
            PathLine { x: 11.4 * badge.u; y: 13.2 * badge.u }
            PathLine { x: 10.2 * badge.u; y: 21.8 * badge.u }
            PathLine { x: 18.8 * badge.u; y: 10.8 * badge.u }
            PathLine { x: 12.6 * badge.u; y: 10.8 * badge.u }
            PathLine { x: 13.6 * badge.u; y: 2.2 * badge.u }
        }
    }

    // 15. DISPLAYS: Monitor silhouette with inner corner bezel detail
    Shape {
        visible: badge.kind === "displays"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: Qt.rgba(1, 1, 1, 0.14)
            strokeColor: badge.glyphColor
            strokeWidth: 2.1 * badge.u
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            startX: 3.2 * badge.u; startY: 4.8 * badge.u
            PathLine { x: 20.8 * badge.u; y: 4.8 * badge.u }
            PathLine { x: 20.8 * badge.u; y: 16.4 * badge.u }
            PathLine { x: 3.2 * badge.u; y: 16.4 * badge.u }
            PathLine { x: 3.2 * badge.u; y: 4.8 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.2 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 8.2 * badge.u; startY: 19.8 * badge.u
            PathLine { x: 15.8 * badge.u; y: 19.8 * badge.u }
        }
    }

    // 16. ACCESSIBILITY: Clean circle + outstretched ergonomic figure
    Shape {
        visible: badge.kind === "accessibility"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 1.9 * badge.u
            PathAngleArc {
                centerX: 12 * badge.u; centerY: 12 * badge.u
                radiusX: 9.2 * badge.u; radiusY: 9.2 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            PathAngleArc {
                centerX: 12 * badge.u; centerY: 7.4 * badge.u
                radiusX: 1.6 * badge.u; radiusY: 1.6 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 1.9 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 7.2 * badge.u; startY: 10.6 * badge.u
            PathLine { x: 16.8 * badge.u; y: 10.6 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 1.9 * badge.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 9.6 * badge.u; startY: 17.6 * badge.u
            PathLine { x: 12 * badge.u; y: 11.2 * badge.u }
            PathLine { x: 14.4 * badge.u; y: 17.6 * badge.u }
        }
    }

    // 17. INPUT & POINTER: Sleek trackpad rectangle + cursor arrow
    Shape {
        visible: badge.kind === "input"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            joinStyle: ShapePath.RoundJoin
            startX: 3.6 * badge.u; startY: 5.0 * badge.u
            PathLine { x: 20.4 * badge.u; y: 5.0 * badge.u }
            PathLine { x: 20.4 * badge.u; y: 19.0 * badge.u }
            PathLine { x: 3.6 * badge.u; y: 19.0 * badge.u }
            PathLine { x: 3.6 * badge.u; y: 5.0 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 1.6 * badge.u
            startX: 4.0 * badge.u; startY: 15.0 * badge.u
            PathLine { x: 20.0 * badge.u; y: 15.0 * badge.u }
        }
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            startX: 10.6 * badge.u; startY: 7.4 * badge.u
            PathLine { x: 10.6 * badge.u; y: 13.4 * badge.u }
            PathLine { x: 12.6 * badge.u; y: 11.8 * badge.u }
            PathLine { x: 15.0 * badge.u; y: 12.4 * badge.u }
            PathLine { x: 10.6 * badge.u; y: 7.4 * badge.u }
        }
    }

    // 18. AUDIO & DEFAULT APPS: Solid speaker cone + acoustic waves
    Shape {
        visible: badge.kind === "audio-defaults"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: badge.glyphColor
            strokeWidth: 1.4 * badge.u
            joinStyle: ShapePath.RoundJoin
            startX: 4.2 * badge.u; startY: 9.6 * badge.u
            PathLine { x: 7.8 * badge.u; y: 9.6 * badge.u }
            PathLine { x: 12.6 * badge.u; y: 5.6 * badge.u }
            PathLine { x: 12.6 * badge.u; y: 18.4 * badge.u }
            PathLine { x: 7.8 * badge.u; y: 14.4 * badge.u }
            PathLine { x: 4.2 * badge.u; y: 14.4 * badge.u }
            PathLine { x: 4.2 * badge.u; y: 9.6 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: 13.0 * badge.u; centerY: 12.0 * badge.u
                radiusX: 4.0 * badge.u; radiusY: 4.0 * badge.u
                startAngle: -48; sweepAngle: 96
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: 13.0 * badge.u; centerY: 12.0 * badge.u
                radiusX: 7.2 * badge.u; radiusY: 7.2 * badge.u
                startAngle: -48; sweepAngle: 96
            }
        }
    }

    // 19. AUDIO MIXER: Vertical fader sliders
    Shape {
        visible: badge.kind === "audioMixer"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 6.4 * badge.u; startY: 4.6 * badge.u
            PathLine { x: 6.4 * badge.u; y: 19.4 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 12.0 * badge.u; startY: 4.6 * badge.u
            PathLine { x: 12.0 * badge.u; y: 19.4 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            capStyle: ShapePath.RoundCap
            startX: 17.6 * badge.u; startY: 4.6 * badge.u
            PathLine { x: 17.6 * badge.u; y: 19.4 * badge.u }
        }
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            PathAngleArc {
                centerX: 6.4 * badge.u; centerY: 9.2 * badge.u
                radiusX: 2.1 * badge.u; radiusY: 2.1 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            PathAngleArc {
                centerX: 12.0 * badge.u; centerY: 14.8 * badge.u
                radiusX: 2.1 * badge.u; radiusY: 2.1 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            fillColor: badge.glyphColor
            strokeColor: "transparent"
            PathAngleArc {
                centerX: 17.6 * badge.u; centerY: 8.6 * badge.u
                radiusX: 2.1 * badge.u; radiusY: 2.1 * badge.u
                startAngle: 0; sweepAngle: 360
            }
        }
    }

    // 20. TABLET & STYLUS: Rounded tablet frame + diagonal stylus pen
    Shape {
        visible: badge.kind === "tablet-stylus"
        anchors.centerIn: parent
        width: badge.s
        height: badge.s
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.0 * badge.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 4.5 * badge.u; startY: 4.8 * badge.u
            PathLine { x: 14.5 * badge.u; y: 4.8 * badge.u }
            PathMove { x: 4.5 * badge.u; y: 4.8 * badge.u }
            PathLine { x: 4.5 * badge.u; y: 19.2 * badge.u }
            PathLine { x: 19.5 * badge.u; y: 19.2 * badge.u }
            PathLine { x: 19.5 * badge.u; y: 11.5 * badge.u }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: badge.glyphColor
            strokeWidth: 2.3 * badge.u
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 11.5 * badge.u; startY: 13.5 * badge.u
            PathLine { x: 19.8 * badge.u; y: 4.5 * badge.u }
        }
    }
}
