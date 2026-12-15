import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: airplaneIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property bool isOn: AirplaneService.enabled
    readonly property color accent: Theme.airplaneOrange

    implicitWidth: stage === "extended" ? Theme.islandExtendedWidth : Theme.islandMinimalSize
    implicitHeight: stage === "extended" ? Theme.islandExtendedHeight : Theme.islandMinimalSize

    function onMinimalClick() {
        AirplaneService.toggle();
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Light Orange Ring + Solid SF Airplane Silhouette)
    // =========================================================================
    Item {
        id: minimalView
        visible: airplaneIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: airplaneIsland.isOn ? 1.0 : 0.0
            accentColor: airplaneIsland.accent
            strokeWidth: 2.4
        }

        AirplaneIcon {
            anchors.centerIn: parent
            iconSize: 16
            iconColor: airplaneIsland.isOn ? airplaneIsland.accent : Theme.tileOffIcon

            Behavior on iconColor {
                ColorAnimation {
                    duration: Theme.scaledDuration(160)
                    easing.type: Easing.OutCubic
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: airplaneIsland.detached
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: airplaneIsland.onMinimalClick()
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110, Calm Warm-Tinted Radio Status & Toggle)
    // =========================================================================
    Item {
        id: extendedView
        visible: airplaneIsland.stage !== "minimal"
        anchors.fill: parent

        // Soft warm ambient wash when Airplane Mode is active
        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusExpanded
            color: airplaneIsland.isOn ? Theme.accentSurface(airplaneIsland.accent, 0.09) : "transparent"

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(160)
                    easing.type: Easing.OutCubic
                }
            }
        }

        MouseArea {
            id: cardClickArea
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: AirplaneService.toggle()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 14
            anchors.bottomMargin: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                AirplaneIcon {
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    Layout.alignment: Qt.AlignVCenter
                    iconSize: 22
                    iconColor: airplaneIsland.isOn ? airplaneIsland.accent : Theme.textMuted

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Airplane Mode"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                // Authentic Apple pill switch (solid semantic fill when ON, frosted well when OFF)
                Rectangle {
                    id: toggleTrack
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 24
                    radius: 12
                    color: airplaneIsland.isOn
                        ? airplaneIsland.accent
                        : Qt.rgba(1, 1, 1, 0.14)
                    antialiasing: true

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(160)
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        id: toggleKnob
                        anchors.verticalCenter: parent.verticalCenter
                        x: airplaneIsland.isOn ? (parent.width - width - 3) : 3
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
                }
            }

            Text {
                Layout.fillWidth: true
                text: AirplaneService.statusSummary
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                wrapMode: Text.WordWrap
                lineHeight: 1.28
                textFormat: Text.PlainText
            }
        }
    }
}
