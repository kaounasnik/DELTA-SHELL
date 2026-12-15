import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: idleIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property int dockedMinimalWidth: 32
    readonly property color accent: Theme.caffeineAmber
    readonly property bool isOn: IdleInhibitorService.active

    implicitWidth: stage === "minimal" ? Theme.islandMinimalSize : 316
    implicitHeight: stage === "minimal" ? Theme.islandMinimalSize : 136

    function onMinimalClick() {
        IdleInhibitorService.toggle();
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Amber Depleting Ring + Steaming CaffeineIcon)
    // =========================================================================
    Item {
        id: minimalView
        visible: idleIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: IdleInhibitorService.remainingFraction
            accentColor: idleIsland.accent
            trackColor: idleIsland.isOn
                ? Qt.rgba(1.0, 0.624, 0.039, 0.20)
                : Qt.rgba(1, 1, 1, 0.10)
            strokeWidth: 2.2
        }

        CaffeineIcon {
            anchors.centerIn: parent
            iconSize: 18
            active: idleIsland.isOn
            animated: minimalView.visible
            activeColor: idleIsland.accent
            inactiveColor: "#8E8E93"
        }

        MouseArea {
            anchors.fill: parent
            enabled: idleIsland.detached
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: idleIsland.onMinimalClick()
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover / Detached — 316x136 Stay-Awake Controls, #000000)
    // =========================================================================
    Item {
        id: extendedView
        visible: idleIsland.stage !== "minimal"
        anchors.fill: parent

        // Whisper-soft amber ambient wash when active
        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusExpanded
            color: idleIsland.isOn ? Theme.accentSurface(idleIsland.accent, 0.07) : "transparent"

            Behavior on color {
                ColorAnimation {
                    duration: Theme.scaledDuration(180)
                    easing.type: Easing.OutCubic
                }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 14
            anchors.bottomMargin: 14
            spacing: 12

            // Top Row: CaffeineIcon + Stay Awake / live status on left, Apple toggle switch on right
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                CaffeineIcon {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    Layout.alignment: Qt.AlignVCenter
                    iconSize: 28
                    active: idleIsland.isOn
                    animated: extendedView.visible
                    activeColor: idleIsland.accent
                    inactiveColor: "#8E8E93"
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: "Stay Awake"
                        color: "#F5F5F7"
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: IdleInhibitorService.statusSubtitle
                        color: idleIsland.isOn ? idleIsland.accent : "#8E8E93"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        font.features: ({ "tnum": 1 })
                        elide: Text.ElideRight
                        textFormat: Text.PlainText

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.scaledDuration(160)
                                easing.type: Easing.OutCubic
                            }
                        }
                    }
                }

                // Authentic Apple pill toggle switch
                Rectangle {
                    id: toggleTrack
                    Layout.preferredWidth: 44
                    Layout.preferredHeight: 26
                    Layout.alignment: Qt.AlignVCenter
                    radius: 13
                    color: idleIsland.isOn
                        ? idleIsland.accent
                        : (toggleArea.containsMouse ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(1, 1, 1, 0.14))
                    scale: toggleArea.pressed ? 0.94 : 1.0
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
                        id: toggleKnob
                        anchors.verticalCenter: parent.verticalCenter
                        x: idleIsland.isOn ? (parent.width - width - 3) : 3
                        width: 20
                        height: 20
                        radius: 10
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
                        id: toggleArea
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: IdleInhibitorService.toggle()
                    }
                }
            }

            // Whisper-thin hairline divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            // Duration Preset Strip: 6 clean frosted pills on one row (∞ · 15m · 30m · 1h · 2h · 4h)
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                spacing: 6

                Repeater {
                    model: IdleInhibitorService.presets

                    delegate: Rectangle {
                        id: presetPill
                        required property var modelData

                        readonly property bool selected: idleIsland.isOn
                            && IdleInhibitorService.durationMin === modelData.minutes

                        Layout.fillWidth: true
                        Layout.preferredHeight: 32
                        radius: 10
                        color: selected
                            ? Qt.rgba(1.0, 0.624, 0.039, 0.22)
                            : (presetArea.containsMouse ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.09))
                        border.width: selected ? 1 : 0
                        border.color: selected ? idleIsland.accent : "transparent"
                        scale: presetArea.pressed ? 0.94 : 1.0
                        antialiasing: true

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.scaledDuration(140)
                                easing.type: Easing.OutCubic
                            }
                        }
                        Behavior on scale {
                            NumberAnimation {
                                duration: Theme.scaledDuration(90)
                                easing.type: Easing.OutCubic
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: presetPill.modelData.label
                            color: presetPill.selected
                                ? idleIsland.accent
                                : (presetArea.containsMouse ? "#FFFFFF" : "#D1D1D6")
                            font.family: Theme.fontFamily
                            font.pixelSize: presetPill.modelData.minutes === 0 ? 15 : 11
                            font.weight: presetPill.selected ? Font.DemiBold : Font.Medium
                            font.features: ({ "tnum": 1 })
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            id: presetArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: IdleInhibitorService.enableFor(presetPill.modelData.minutes)
                        }
                    }
                }
            }
        }
    }
}
