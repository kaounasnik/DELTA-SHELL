import QtQuick
import QtQuick.Layouts
import "../core"
import "../components"

Item {
    id: tile

    required property var islandMeta
    property bool docked: false
    property bool detached: false
    property bool actionActive: false
    property bool isHome: false
    property bool inHomeTab: false

    readonly property bool isActionTile: islandMeta.islandType === "action"
    readonly property bool isPowerTile: islandMeta.id === "power"
    readonly property bool isActive: isActionTile ? actionActive : (docked || detached)
    readonly property color accentColor: Theme.accentByToken(islandMeta.accentToken)
    property real pulseScale: 1.0

    // Bare cell — no outer card rectangle, strictly circle + centered label
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        anchors.topMargin: 6
        anchors.bottomMargin: 4
        spacing: 7

        // Bare 48x48 minimal island circle
        Item {
            id: circleWrapper
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 48
            Layout.preferredHeight: 48

            scale: tile.pulseScale

            SequentialAnimation {
                id: homePulseAnim
                NumberAnimation {
                    target: tile
                    property: "pulseScale"
                    to: 1.12
                    duration: 90
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: tile
                    property: "pulseScale"
                    to: 1.0
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }

            // Pure #000000 circular minimal island body
            Rectangle {
                id: islandCircle
                anchors.fill: parent
                radius: width / 2
                color: Theme.bgPill
                border.width: 1
                border.color: {
                    if (tile.isPowerTile) {
                        if (tileArea.pressed) return Theme.accentSurface(tile.accentColor, 0.72);
                        if (tile.isActive || tileArea.containsMouse) return Theme.accentSurface(tile.accentColor, 0.58);
                        return Theme.accentSurface(tile.accentColor, 0.22);
                    }
                    if (tile.isActive) {
                        return Theme.accentSurface(tile.accentColor, tileArea.containsMouse ? 0.85 : 0.65);
                    }
                    if (tile.isActionTile && tileArea.containsMouse) {
                        return Theme.accentSurface(tile.accentColor, 0.55);
                    }
                    return tileArea.containsMouse ? Qt.rgba(1, 1, 1, 0.28) : Theme.borderHairline;
                }
                antialiasing: true
                transformOrigin: Item.Center

                states: [
                    State {
                        name: "pressed"
                        when: tileArea.pressed
                        PropertyChanges {
                            islandCircle.scale: tile.isPowerTile ? 0.93 : 0.94
                        }
                    },
                    State {
                        name: "hovered"
                        when: tileArea.containsMouse
                        PropertyChanges {
                            islandCircle.scale: tile.isPowerTile ? 1.04 : 1.06
                        }
                    }
                ]

                transitions: [
                    Transition {
                        to: "pressed"
                        NumberAnimation {
                            property: "scale"
                            duration: Theme.scaledDuration(65)
                            easing.type: Easing.OutQuad
                        }
                    },
                    Transition {
                        from: "*"
                        to: "*"
                        NumberAnimation {
                            property: "scale"
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                ]

                Behavior on border.color {
                    ColorAnimation {
                        duration: Theme.scaledDuration(140)
                        easing.type: Easing.OutCubic
                    }
                }

                // Soft inner semantic tint when active
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: width / 2
                    color: {
                        if (tile.isPowerTile) {
                            if (tileArea.pressed) return Theme.accentSurface(tile.accentColor, 0.28);
                            if (tile.isActive || tileArea.containsMouse) return Theme.accentSurface(tile.accentColor, 0.20);
                            return Theme.accentSurface(tile.accentColor, 0.08);
                        }
                        if (tile.isActive) {
                            return Theme.accentSurface(tile.accentColor, tileArea.containsMouse ? 0.26 : 0.20);
                        }
                        if (tile.isActionTile && tileArea.containsMouse) {
                            return Theme.accentSurface(tile.accentColor, 0.14);
                        }
                        return "transparent";
                    }

                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                PowerActionIcon {
                    visible: tile.isPowerTile
                    anchors.centerIn: parent
                    kind: "poweroff"
                    iconSize: 20
                    strokeWidth: 1.85
                    iconColor: (tile.isActive || tileArea.containsMouse || tileArea.pressed)
                        ? tile.accentColor
                        : Theme.accentSurface(tile.accentColor, 0.78)

                    Behavior on iconColor {
                        ColorAnimation {
                            duration: Theme.scaledDuration(140)
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                IconGlyph {
                    visible: !tile.isPowerTile
                    anchors.centerIn: parent
                    glyph: tile.islandMeta.icon || "\uf111"
                    color: {
                        if (tile.isActive) return tile.accentColor;
                        if (tile.isActionTile && tileArea.containsMouse) return tile.accentColor;
                        return Theme.tileOffIcon;
                    }
                    size: 17

                    Behavior on color {
                        ColorAnimation { duration: Theme.animFast }
                    }
                }
            }

            // Detached/pinned badge shown exclusively for standard detached islands
            Rectangle {
                id: pinBadge
                visible: !tile.isActionTile && tile.detached
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: -2
                anchors.rightMargin: -2
                width: 17
                height: 17
                radius: 8.5
                color: Theme.bgPill
                border.width: 1
                border.color: Theme.accentSurface(tile.accentColor, 0.72)

                IconGlyph {
                    anchors.centerIn: parent
                    glyph: "\uf08d"
                    color: tile.accentColor
                    size: 8
                }
            }

            // Minimal Home membership dot shown strictly on non-Home tabs
            Rectangle {
                id: homeDot
                visible: tile.isHome && !tile.inHomeTab
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.bottomMargin: 1
                anchors.rightMargin: 1
                width: 8
                height: 8
                radius: 4
                color: Theme.bgPill
                border.width: 1
                border.color: Theme.borderHairline

                Rectangle {
                    anchors.centerIn: parent
                    width: 4
                    height: 4
                    radius: 2
                    color: tile.isActive ? tile.accentColor : Theme.textMuted
                }
            }
        }

        // Island name centered cleanly underneath (max 2 lines)
        Text {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop | Qt.AlignHCenter
            text: tile.islandMeta.name
            color: (tile.isActive || (tile.isActionTile && tileArea.containsMouse))
                ? Theme.textPrimary
                : Theme.textMuted
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontXs
            font.weight: tile.isActive ? Font.Medium : Font.Normal
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        Item {
            Layout.fillHeight: true
        }
    }

    MouseArea {
        id: tileArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                ShellState.toggleHome(tile.islandMeta.id);
                homePulseAnim.restart();
                return;
            }

            if (tile.isActionTile) {
                ShellState.triggerActionIsland(tile.islandMeta.id);
                return;
            }

            if (tile.isActive) {
                ShellState.closeIsland(tile.islandMeta.id);
            } else {
                ShellState.activateIsland(tile.islandMeta.id);
            }
        }
    }
}
