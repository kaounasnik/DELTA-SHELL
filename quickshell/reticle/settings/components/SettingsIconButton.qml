import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"

// Crisp SF-style monochrome vector action button (zero wireframe font glyphs, zero colored rims)
Rectangle {
    id: iconBtn

    property string kind: "up" // "up" | "down" | "edit" | "remove" | "plus"
    property bool active: false
    property bool destructive: false
    readonly property color glyphColor: {
        if (iconBtn.active) return "#FFFFFF";
        if (iconBtn.destructive && btnMouse.containsMouse && iconBtn.enabled) return Theme.critical;
        return (btnMouse.containsMouse && iconBtn.enabled) ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.78);
    }

    signal triggered()

    Layout.preferredWidth: 26
    Layout.preferredHeight: 26
    implicitWidth: 26
    implicitHeight: 26
    width: 26
    height: 26
    radius: 7
    scale: btnMouse.pressed ? 0.94 : 1.0
    opacity: enabled ? 1.0 : 0.28
    color: {
        if (active) {
            return Theme.toggleActiveBlue;
        }
        if (destructive && btnMouse.containsMouse && enabled) {
            return Theme.accentSurface(Theme.critical, 0.24);
        }
        if (btnMouse.pressed && enabled) {
            return Qt.rgba(1, 1, 1, 0.20);
        }
        return (btnMouse.containsMouse && enabled)
            ? Qt.rgba(1, 1, 1, 0.16)
            : Qt.rgba(1, 1, 1, 0.08);
    }
    antialiasing: true

    Behavior on color {
        ColorAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
    }
    Behavior on scale {
        NumberAnimation { duration: Theme.scaledDuration(90); easing.type: Easing.OutCubic }
    }
    Behavior on opacity {
        NumberAnimation { duration: Theme.scaledDuration(130); easing.type: Easing.OutCubic }
    }

    Shape {
        anchors.centerIn: parent
        width: 14
        height: 14
        preferredRendererType: Shape.CurveRenderer
        antialiasing: true

        // Up arrow
        ShapePath {
            strokeColor: iconBtn.kind === "up" ? iconBtn.glyphColor : "transparent"
            fillColor: "transparent"
            strokeWidth: 1.8
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 7.0; startY: 11.2
            PathLine { x: 7.0; y: 3.0 }
        }
        ShapePath {
            strokeColor: iconBtn.kind === "up" ? iconBtn.glyphColor : "transparent"
            fillColor: "transparent"
            strokeWidth: 1.8
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 3.6; startY: 6.2
            PathLine { x: 7.0; y: 2.8 }
            PathLine { x: 10.4; y: 6.2 }
        }

        // Down arrow
        ShapePath {
            strokeColor: iconBtn.kind === "down" ? iconBtn.glyphColor : "transparent"
            fillColor: "transparent"
            strokeWidth: 1.8
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 7.0; startY: 2.8
            PathLine { x: 7.0; y: 11.0 }
        }
        ShapePath {
            strokeColor: iconBtn.kind === "down" ? iconBtn.glyphColor : "transparent"
            fillColor: "transparent"
            strokeWidth: 1.8
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 3.6; startY: 7.8
            PathLine { x: 7.0; y: 11.2 }
            PathLine { x: 10.4; y: 7.8 }
        }

        // Edit pencil
        ShapePath {
            strokeColor: iconBtn.kind === "edit" ? iconBtn.glyphColor : "transparent"
            fillColor: "transparent"
            strokeWidth: 1.65
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            startX: 3.0; startY: 11.0
            PathLine { x: 3.8; y: 8.2 }
            PathLine { x: 9.2; y: 2.8 }
            PathLine { x: 11.2; y: 4.8 }
            PathLine { x: 5.8; y: 10.2 }
            PathLine { x: 3.0; y: 11.0 }
        }

        // Remove minus bar
        ShapePath {
            strokeColor: iconBtn.kind === "remove" ? iconBtn.glyphColor : "transparent"
            fillColor: "transparent"
            strokeWidth: 1.9
            capStyle: ShapePath.RoundCap
            startX: 3.2; startY: 7.0
            PathLine { x: 10.8; y: 7.0 }
        }

        // Plus glyph
        ShapePath {
            strokeColor: iconBtn.kind === "plus" ? iconBtn.glyphColor : "transparent"
            fillColor: "transparent"
            strokeWidth: 1.8
            capStyle: ShapePath.RoundCap
            startX: 7.0; startY: 3.0
            PathLine { x: 7.0; y: 11.0 }
        }
        ShapePath {
            strokeColor: iconBtn.kind === "plus" ? iconBtn.glyphColor : "transparent"
            fillColor: "transparent"
            strokeWidth: 1.8
            capStyle: ShapePath.RoundCap
            startX: 3.0; startY: 7.0
            PathLine { x: 11.0; y: 7.0 }
        }
    }

    MouseArea {
        id: btnMouse
        anchors.fill: parent
        enabled: iconBtn.enabled
        hoverEnabled: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: iconBtn.triggered()
    }
}
