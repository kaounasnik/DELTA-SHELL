import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: btIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property bool hostedInSettings: false
    property var windowRef: null

    readonly property color accent: Theme.toggleActiveBlue
    readonly property bool isOn: BluetoothService.enabled
    readonly property var connectedList: BluetoothService.connectedDevices
    readonly property int connCount: BluetoothService.connectedCount

    readonly property string connectedSummary: {
        if (!BluetoothService.hasAdapter) {
            return "No Bluetooth adapter found";
        }
        if (!isOn) {
            return "Bluetooth is turned off";
        }
        if (connCount <= 0) {
            return "No devices connected";
        }
        const names = [];
        for (let i = 0; i < connectedList.length; ++i) {
            names.push(BluetoothService.deviceLabel(connectedList[i]));
        }
        return connCount + " connected · " + names.join(", ");
    }

    implicitWidth: stage === "minimal" ? Theme.islandMinimalSize : Theme.islandExtendedWidth
    implicitHeight: stage === "minimal" ? Theme.islandMinimalSize : Theme.islandExtendedHeight

    function onMinimalClick() {
        if (!hostedInSettings) {
            ShellState.setHovered("");
        }
        BluetoothService.openManager();
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Crisp Bluetooth Glyph + Active Ring/Tint)
    // =========================================================================
    Item {
        id: minimalView
        visible: btIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: (btIsland.isOn && btIsland.connCount > 0)
                ? Theme.accentSurface(btIsland.accent, 0.14)
                : "transparent"
            antialiasing: true

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(160)
                    easing.type: Easing.OutCubic
                }
            }
        }

        RingProgress {
            anchors.fill: parent
            value: (btIsland.isOn && btIsland.connCount > 0) ? 1.0 : 0.0
            accentColor: btIsland.accent
            trackColor: "transparent"
            strokeWidth: 2.2
        }

        IconGlyph {
            anchors.centerIn: parent
            glyph: "\uf294"
            color: btIsland.isOn ? btIsland.accent : Theme.tileOffIcon
            size: 17

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(160)
                    easing.type: Easing.OutCubic
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: btIsland.detached
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: btIsland.onMinimalClick()
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110, Power Toggle + Summary + Open Blueman)
    // =========================================================================
    Item {
        id: extendedView
        visible: btIsland.stage !== "minimal"
        anchors.fill: parent

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            anchors.topMargin: 12
            anchors.bottomMargin: 12
            spacing: 6

            // Header row: Bluetooth icon + title + authentic Apple pill toggle
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                IconGlyph {
                    Layout.preferredWidth: 18
                    Layout.alignment: Qt.AlignVCenter
                    glyph: "\uf294"
                    color: btIsland.isOn ? btIsland.accent : Theme.textMuted
                    size: 16

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Bluetooth"
                    color: btIsland.isOn ? Theme.textPrimary : Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                // Apple HIG pill switch (solid toggle-active blue when ON, frosted well when OFF)
                Rectangle {
                    id: powerSwitchTrack
                    visible: BluetoothService.hasAdapter
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 24
                    radius: 12
                    color: btIsland.isOn
                        ? btIsland.accent
                        : Qt.rgba(1, 1, 1, 0.14)
                    scale: powerSwitchArea.pressed ? 0.94 : 1.0
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutCubic
                        }
                    }

                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.scaledDuration(90)
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        id: powerSwitchKnob
                        anchors.verticalCenter: parent.verticalCenter
                        x: btIsland.isOn ? (parent.width - width - 3) : 3
                        width: 18
                        height: 18
                        radius: 9
                        color: "#FFFFFF"
                        antialiasing: true

                        Behavior on x {
                            NumberAnimation {
                                duration: Theme.scaledDuration(180)
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    MouseArea {
                        id: powerSwitchArea
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: BluetoothService.setEnabled(!btIsland.isOn)
                    }
                }
            }

            // Connected devices summary row (count + names)
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    visible: btIsland.isOn && btIsland.connCount > 0
                    Layout.preferredWidth: 6
                    Layout.preferredHeight: 6
                    Layout.alignment: Qt.AlignVCenter
                    radius: 3
                    color: Theme.positive
                    antialiasing: true
                }

                Text {
                    Layout.fillWidth: true
                    text: btIsland.connectedSummary
                    color: (btIsland.isOn && btIsland.connCount > 0)
                        ? Theme.textPrimary
                        : Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: (btIsland.isOn && btIsland.connCount > 0) ? Font.Medium : Font.Normal
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Item {
                Layout.fillHeight: true
            }

            // Prominent "Open Blueman" pill button (frosted well -> solid toggleActiveBlue on hover)
            Rectangle {
                id: openBluemanBtn
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: 16
                color: openBtnArea.pressed
                    ? Qt.darker(btIsland.accent, 1.08)
                    : (openBtnArea.containsMouse ? btIsland.accent : Qt.rgba(1, 1, 1, 0.11))
                scale: openBtnArea.pressed ? 0.96 : 1.0
                antialiasing: true

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(150)
                        easing.type: Easing.OutCubic
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.scaledDuration(90)
                        easing.type: Easing.OutCubic
                    }
                }

                RowLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: "Open Blueman"
                        color: openBtnArea.containsMouse ? "#FFFFFF" : "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSm
                        font.weight: Font.Medium
                        textFormat: Text.PlainText

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.scaledDuration(150)
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    // Crisp SF-style arrow-up-right glyph
                    Shape {
                        Layout.preferredWidth: 10
                        Layout.preferredHeight: 10
                        Layout.alignment: Qt.AlignVCenter
                        preferredRendererType: Shape.CurveRenderer
                        antialiasing: true

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: openBtnArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.62)
                            strokeWidth: 1.75
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin

                            startX: 2.0
                            startY: 8.0
                            PathLine { x: 8.0; y: 2.0 }
                        }

                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: openBtnArea.containsMouse ? "#FFFFFF" : Qt.rgba(1, 1, 1, 0.62)
                            strokeWidth: 1.75
                            capStyle: ShapePath.RoundCap
                            joinStyle: ShapePath.RoundJoin

                            startX: 3.5
                            startY: 2.0
                            PathLine { x: 8.0; y: 2.0 }
                            PathLine { x: 8.0; y: 6.5 }
                        }
                    }
                }

                MouseArea {
                    id: openBtnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (!btIsland.hostedInSettings) {
                            ShellState.setHovered("");
                        }
                        BluetoothService.openManager();
                    }
                }
            }
        }
    }
}
