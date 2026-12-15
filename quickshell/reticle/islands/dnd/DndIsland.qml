import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: dndIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property bool isOn: NotifService.dndEnabled
    readonly property color accent: Theme.focus

    implicitWidth: stage === "extended" ? Theme.islandExtendedWidth : Theme.islandMinimalSize
    implicitHeight: stage === "extended" ? Theme.islandExtendedHeight : Theme.islandMinimalSize

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Focus Purple Ring + Half-Moon — Click Toggles DND)
    // =========================================================================
    Item {
        id: minimalView
        visible: dndIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: dndIsland.isOn ? 1.0 : 0.0
            accentColor: dndIsland.accent
            strokeWidth: 2.4
        }

        IconGlyph {
            anchors.centerIn: parent
            glyph: "\uf186"
            color: dndIsland.isOn ? dndIsland.accent : Theme.tileOffIcon
            size: 16
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: NotifService.toggleDnd()
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110, Calm Purple-Tinted DND Status & Toggle)
    // =========================================================================
    Item {
        id: extendedView
        visible: dndIsland.stage !== "minimal"
        anchors.fill: parent

        // Soft calm purple tint when active
        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusExpanded
            color: dndIsland.isOn ? Theme.accentSurface(dndIsland.accent, 0.10) : "transparent"

            Behavior on color {
                ColorAnimation { duration: Theme.animFast }
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            cursorShape: Qt.PointingHandCursor
            onClicked: NotifService.toggleDnd()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            anchors.topMargin: 14
            anchors.bottomMargin: 14
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                IconGlyph {
                    Layout.preferredWidth: 26
                    Layout.alignment: Qt.AlignVCenter
                    glyph: "\uf186"
                    color: dndIsland.isOn ? dndIsland.accent : Theme.textMuted
                    size: 24
                }

                Text {
                    Layout.fillWidth: true
                    text: "Do Not Disturb"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                // Sleek on/off toggle pill
                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 22
                    radius: 11
                    color: dndIsland.isOn
                        ? Theme.accentSurface(dndIsland.accent, 0.30)
                        : Theme.tileOffBg
                    border.width: 1
                    border.color: dndIsland.isOn
                        ? Theme.accentSurface(dndIsland.accent, 0.72)
                        : Theme.borderHairline
                    antialiasing: true

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: dndIsland.isOn ? (parent.width - width - 3) : 3
                        width: 16
                        height: 16
                        radius: 8
                        color: dndIsland.isOn ? dndIsland.accent : Theme.textMuted
                        antialiasing: true

                        Behavior on x {
                            NumberAnimation { duration: Theme.animFast; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: dndIsland.isOn
                    ? "Pop-ups and alerts are silenced. Notifications are saved quietly in your feed."
                    : "Click to silence pop-up toasts and keep notifications quiet."
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                wrapMode: Text.WordWrap
                lineHeight: 1.25
                textFormat: Text.PlainText
            }
        }
    }
}
