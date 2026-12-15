import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: timerIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.timerOrange
    readonly property bool isRunning: TimerService.swRunning
    readonly property bool isStarted: TimerService.swStarted
    readonly property string formattedTime: TimerService.swFormatted

    // Explicit deterministic dimensions per stage for IslandHost & DetachedHost
    implicitWidth: stage === "extended" ? Theme.islandExtendedWidth : TimerService.swMinimalWidth
    implicitHeight: stage === "extended" ? Theme.islandExtendedHeight : Theme.islandMinimalSize

    function onMinimalClick() {
        TimerService.swToggle();
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 6/8 Gauge Icon OR Dynamic Morphing Time Pill)
    // =========================================================================
    Item {
        id: minimalView
        visible: timerIsland.stage === "minimal"
        anchors.fill: parent

        Rectangle {
            id: minimalCapsule
            anchors.fill: parent
            radius: height / 2
            color: timerIsland.isStarted
                ? Theme.accentSurface(timerIsland.accent, timerIsland.isRunning ? 0.16 : 0.09)
                : Qt.rgba(1, 1, 1, 0.06)
            clip: true
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(180)
                    easing.type: Easing.OutCubic
                }
            }

            // Idle 32x32 centered 6/8 gauge icon
            TimerGaugeIcon {
                anchors.centerIn: parent
                visible: !timerIsland.isStarted
                iconSize: 19
                strokeWidth: 1.9
                iconColor: timerIsland.accent
            }

            // Active horizontal pill: 6/8 gauge icon + live tabular elapsed readout
            Row {
                anchors.centerIn: parent
                visible: timerIsland.isStarted
                spacing: 5

                TimerGaugeIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 16
                    strokeWidth: 1.85
                    iconColor: timerIsland.accent
                    opacity: timerIsland.isRunning ? 1.0 : 0.65

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: timerIsland.formattedTime
                    color: timerIsland.isRunning ? "#F5F5F7" : Qt.rgba(1, 1, 1, 0.64)
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover / Detached — 260x110, Tabular Readout + Controls)
    // =========================================================================
    Item {
        id: extendedView
        visible: timerIsland.stage !== "minimal"
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 10
            anchors.bottomMargin: 12
            spacing: 10

            // Prominent tabular time readout
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 8

                TimerGaugeIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 18
                    strokeWidth: 1.95
                    iconColor: timerIsland.accent
                    opacity: timerIsland.isStarted ? (timerIsland.isRunning ? 1.0 : 0.65) : 0.85
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: timerIsland.formattedTime
                    color: {
                        if (!timerIsland.isStarted) return Qt.rgba(1, 1, 1, 0.56);
                        return timerIsland.isRunning ? "#F5F5F7" : Qt.rgba(1, 1, 1, 0.72);
                    }
                    font.family: Theme.fontFamily
                    font.pixelSize: timerIsland.formattedTime.length <= 5
                        ? 28
                        : (timerIsland.formattedTime.length <= 8 ? 24 : 19)
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(150)
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            // Action controls directly beneath readout
            Row {
                Layout.alignment: Qt.AlignHCenter
                spacing: 14

                // Primary Play / Pause / Resume solid Apple circle (#FFB340 fill + pure #FFFFFF silhouette)
                ActionCircleButton {
                    kind: timerIsland.isRunning ? "pause" : "play"
                    primary: true
                    fillAccent: timerIsland.accent
                    onTriggered: TimerService.swToggle()
                }

                // Abort (x) button shown only while started (running or paused)
                ActionCircleButton {
                    visible: timerIsland.isStarted
                    kind: "abort"
                    primary: false
                    fillAccent: Theme.critical
                    onTriggered: TimerService.swAbort()
                }
            }
        }
    }

    // =========================================================================
    // APPLE HIG SOLID / FROSTED CIRCULAR ACTION BUTTONS (QtQuick.Shapes)
    // =========================================================================
    component ActionCircleButton: Rectangle {
        id: btn

        property string kind: "play" // "play" | "pause" | "abort"
        property bool primary: true
        property color fillAccent: Theme.timerOrange

        signal triggered()

        width: 38
        height: 38
        radius: 19
        antialiasing: true
        transformOrigin: Item.Center

        color: {
            if (primary) {
                if (btnArea.pressed) return Qt.darker(fillAccent, 1.12);
                return btnArea.containsMouse ? Qt.lighter(fillAccent, 1.07) : fillAccent;
            }
            if (btnArea.pressed) return Theme.accentSurface(fillAccent, 0.34);
            return btnArea.containsMouse ? Theme.accentSurface(fillAccent, 0.22) : Qt.rgba(1, 1, 1, 0.11);
        }

        scale: btnArea.pressed ? 0.93 : (btnArea.containsMouse ? 1.05 : 1.0)

        Behavior on color {
            ColorAnimation {
                duration: Theme.scaledDuration(150)
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.scaledDuration(140)
                easing.type: Easing.OutCubic
            }
        }

        // Solid Play silhouette (optically nudged +1px right)
        Shape {
            visible: btn.kind === "play"
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: 1
            width: 16
            height: 16
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            ShapePath {
                fillColor: "#FFFFFF"
                strokeColor: "#FFFFFF"
                strokeWidth: 1.4
                joinStyle: ShapePath.RoundJoin
                capStyle: ShapePath.RoundCap

                startX: 3.2
                startY: 2.2
                PathLine { x: 13.4; y: 8.0 }
                PathLine { x: 3.2; y: 13.8 }
                PathLine { x: 3.2; y: 2.2 }
            }
        }

        // Solid Pause twin rounded bars
        Row {
            visible: btn.kind === "pause"
            anchors.centerIn: parent
            spacing: 3.5

            Rectangle {
                width: 3.8
                height: 13
                radius: 1.6
                color: "#FFFFFF"
                antialiasing: true
            }

            Rectangle {
                width: 3.8
                height: 13
                radius: 1.6
                color: "#FFFFFF"
                antialiasing: true
            }
        }

        // Crisp Abort (x) vector
        Shape {
            id: abortShape
            visible: btn.kind === "abort"
            anchors.centerIn: parent
            width: 14
            height: 14
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            readonly property color glyphColor: (btnArea.containsMouse || btnArea.pressed)
                ? Theme.critical
                : Qt.rgba(1, 1, 1, 0.82)

            ShapePath {
                fillColor: "transparent"
                strokeColor: abortShape.glyphColor
                strokeWidth: 2.2
                capStyle: ShapePath.RoundCap

                startX: 2.6
                startY: 2.6
                PathLine { x: 11.4; y: 11.4 }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: abortShape.glyphColor
                strokeWidth: 2.2
                capStyle: ShapePath.RoundCap

                startX: 11.4
                startY: 2.6
                PathLine { x: 2.6; y: 11.4 }
            }
        }

        MouseArea {
            id: btnArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.triggered()
        }
    }
}
