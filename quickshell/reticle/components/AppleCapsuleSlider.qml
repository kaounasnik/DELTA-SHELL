// iOS 18 / macOS Sequoia thick-capsule slider with embedded vector icon
import QtQuick
import QtQuick.Shapes
import "../core"

Item {
    id: slider

    property real value: 0.0
    property color fillColor: (Settings.systemAccent && Settings.systemAccent.trim().toUpperCase() !== "#F5F5F7")
        ? Theme.systemAccent
        : "#FFFFFF"
    property real stepSize: 0.05
    property bool interactive: true
    // Supported iconKind: "sun" | "keyboard" | "audio" | "none"
    property string iconKind: "sun"
    property color iconColor: Theme.brightnessSunIcon
    property bool muted: false
    property string valueText: ""
    property bool iconClickable: false

    signal moved(real newValue)
    signal iconClicked()

    property real dragValue: 0.0
    property real wheelAccum: 0
    readonly property bool dragging: dragArea.pressed

    readonly property bool isLightFill: {
        const c = Qt.color(fillColor);
        return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) > 0.65;
    }

    readonly property real resolvedFillWidth: slider.dragValue <= 0.001
        ? 0
        : Math.max(height, Math.round(width * slider.dragValue))

    readonly property bool fillCoversIcon: slider.dragValue > 0.001 && resolvedFillWidth >= 26
    readonly property bool fillCoversRightText: slider.dragValue > 0.001 && resolvedFillWidth >= (width - 36)

    readonly property color effectiveIconColor: {
        if (iconKind === "audio") {
            if (muted) {
                return fillCoversIcon && isLightFill ? Qt.rgba(0, 0, 0, 0.42) : Qt.rgba(1, 1, 1, 0.42);
            }
            return fillCoversIcon && isLightFill ? "#1C1C1E" : "#F5F5F7";
        }
        if (fillCoversIcon && isLightFill) {
            if (iconKind === "sun") {
                return "#E08426";
            }
            if (iconKind === "keyboard") {
                return "#2C94E3";
            }
            return "#1C1C1E";
        }
        return iconColor;
    }

    implicitWidth: 240
    implicitHeight: 32

    function clamp01(v) {
        const n = Number(v);
        if (isNaN(n)) {
            return 0.0;
        }
        return Math.max(0.0, Math.min(1.0, n));
    }

    function valueFromX(px) {
        const pad = 4;
        const usable = Math.max(1, width - pad * 2);
        return clamp01((px - pad) / usable);
    }

    function commitDragX(px) {
        const nextVal = valueFromX(px);
        if (Math.abs(nextVal - dragValue) >= 0.0005 || nextVal === 0.0 || nextVal === 1.0) {
            dragValue = nextVal;
            moved(nextVal);
        }
    }

    Component.onCompleted: {
        dragValue = clamp01(value);
    }

    onValueChanged: {
        if (!dragArea.pressed) {
            dragValue = clamp01(value);
        }
    }

    // Thick frosted capsule track (zero harsh outline)
    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: dragArea.containsMouse || dragArea.pressed
            ? Qt.rgba(1, 1, 1, 0.15)
            : Qt.rgba(1, 1, 1, 0.12)
        antialiasing: true

        Behavior on color {
            ColorAnimation {
                duration: Theme.scaledDuration(140)
                easing.type: Easing.OutCubic
            }
        }

        // Smooth end-to-end pure #FFFFFF / systemAccent fill capsule
        Rectangle {
            id: fillBar
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: slider.resolvedFillWidth
            radius: height / 2
            color: slider.fillColor
            opacity: slider.dragValue <= 0.001 ? 0.0 : (slider.muted ? 0.45 : 1.0)
            antialiasing: true

            Behavior on width {
                enabled: !dragArea.pressed
                NumberAnimation {
                    duration: Theme.scaledDuration(120)
                    easing.type: Easing.OutCubic
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.scaledDuration(120)
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    // Pointer drag & wheel capture across the entire capsule
    WheelHandler {
        enabled: slider.interactive
        acceptedDevices: PointerDevice.AllDevices
        onWheel: event => {
            if (dragArea.pressed) {
                return;
            }
            const delta = (Math.abs(event.angleDelta.y) >= Math.abs(event.angleDelta.x))
                ? event.angleDelta.y
                : event.angleDelta.x;
            if (delta === 0) {
                return;
            }
            slider.wheelAccum += delta;
            if (slider.wheelAccum >= 120) {
                const nextUp = slider.clamp01(slider.dragValue + slider.stepSize);
                slider.wheelAccum = 0;
                slider.dragValue = nextUp;
                slider.moved(nextUp);
            } else if (slider.wheelAccum <= -120) {
                const nextDown = slider.clamp01(slider.dragValue - slider.stepSize);
                slider.wheelAccum = 0;
                slider.dragValue = nextDown;
                slider.moved(nextDown);
            }
        }
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        enabled: slider.interactive
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.PointingHandCursor

        onPressed: mouse => {
            slider.commitDragX(mouse.x);
        }

        onPositionChanged: mouse => {
            if (pressed) {
                slider.commitDragX(mouse.x);
            }
        }
    }

    // Vector icon seated cleanly inside the left end of the thick capsule
    Item {
        id: iconWell
        visible: slider.iconKind !== "none"
        z: 2
        anchors.left: parent.left
        anchors.leftMargin: 7
        anchors.verticalCenter: parent.verticalCenter
        width: 20
        height: 20

        SunBrightnessIcon {
            visible: slider.iconKind === "sun"
            anchors.centerIn: parent
            scale: 0.92
            accentColor: slider.effectiveIconColor

            Behavior on accentColor {
                ColorAnimation { duration: Theme.scaledDuration(120) }
            }
        }

        KeyboardBacklightIcon {
            visible: slider.iconKind === "keyboard"
            anchors.centerIn: parent
            scale: 0.94
            accentColor: slider.effectiveIconColor

            Behavior on accentColor {
                ColorAnimation { duration: Theme.scaledDuration(120) }
            }
        }

        // SF-Symbol solid speaker cone + waves
        Shape {
            visible: slider.iconKind === "audio"
            anchors.centerIn: parent
            width: 18
            height: 18
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            // Solid speaker body
            ShapePath {
                fillColor: slider.effectiveIconColor
                strokeColor: "transparent"
                strokeWidth: 0

                startX: 2.2; startY: 6.6
                PathLine { x: 5.4; y: 6.6 }
                PathLine { x: 9.6; y: 3.3 }
                PathLine { x: 9.6; y: 14.7 }
                PathLine { x: 5.4; y: 11.4 }
                PathLine { x: 2.2; y: 11.4 }
                PathLine { x: 2.2; y: 6.6 }
            }

            // Inner sound wave
            ShapePath {
                fillColor: "transparent"
                strokeColor: (!slider.muted && slider.dragValue > 0.02)
                    ? slider.effectiveIconColor
                    : "transparent"
                strokeWidth: 1.7
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: 10.6; centerY: 9.0
                    radiusX: 2.8; radiusY: 2.8
                    startAngle: -46; sweepAngle: 92
                    moveToStart: true
                }
            }

            // Outer sound wave
            ShapePath {
                fillColor: "transparent"
                strokeColor: (!slider.muted && slider.dragValue > 0.48)
                    ? slider.effectiveIconColor
                    : "transparent"
                strokeWidth: 1.7
                capStyle: ShapePath.RoundCap

                PathAngleArc {
                    centerX: 10.6; centerY: 9.0
                    radiusX: 5.4; radiusY: 5.4
                    startAngle: -48; sweepAngle: 96
                    moveToStart: true
                }
            }

            // Mute diagonal slash
            ShapePath {
                fillColor: "transparent"
                strokeColor: slider.muted ? slider.effectiveIconColor : "transparent"
                strokeWidth: 1.8
                capStyle: ShapePath.RoundCap

                startX: 12.2; startY: 6.4
                PathLine { x: 16.4; y: 11.6 }
            }
        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            enabled: slider.iconClickable
            cursorShape: Qt.PointingHandCursor
            onClicked: slider.iconClicked()
        }
    }

    // Quiet tabular percentage readout inside the right end of the capsule
    Text {
        visible: slider.valueText.length > 0
        z: 2
        anchors.right: parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: slider.valueText
        color: (slider.fillCoversRightText && slider.isLightFill)
            ? Qt.rgba(0, 0, 0, 0.56)
            : Qt.rgba(1, 1, 1, 0.56)
        font.family: Theme.fontFamily
        font.pixelSize: 11
        font.weight: Font.Medium
        font.features: ({ "tnum": 1 })
        textFormat: Text.PlainText

        Behavior on color {
            ColorAnimation { duration: Theme.scaledDuration(120) }
        }
    }
}
