import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: memoryIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    // Inline Wayland-safe confirmation target PID (never a Qt Menu popup)
    property int confirmKillPid: -1

    readonly property color accent: Theme.memoryIndigo
    readonly property int pct: TelemetryService.memPercent
    readonly property string usedText: TelemetryService.memUsedGb.toFixed(1) + " GB"
    readonly property string availText: TelemetryService.memAvailableGb.toFixed(1) + " GB"
    readonly property string totalText: TelemetryService.memTotalGb.toFixed(1) + " GB"
    readonly property var processes: TelemetryService.topMemProcesses

    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (stage === "extended") return Theme.islandExtendedWidth;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 288;
        if (stage === "extended") return Theme.islandExtendedHeight;
        return Theme.islandMinimalSize;
    }

    onStageChanged: {
        if (stage !== "expanded" && confirmKillPid !== -1) {
            confirmKillPid = -1;
        }
    }

    // SF-Symbol-inspired crisp RAM DIMM module icon
    component RamVectorIcon: Item {
        id: iconRoot

        property color iconColor: Theme.memoryIndigo
        property real iconSize: 16

        implicitWidth: iconSize
        implicitHeight: iconSize

        readonly property real bodyW: Math.round(iconSize * 0.88)
        readonly property real bodyH: Math.round(iconSize * 0.48)
        readonly property real strokeW: Math.max(1.25, iconSize * 0.085)

        Rectangle {
            id: stick
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -Math.round(iconRoot.iconSize * 0.06)
            width: iconRoot.bodyW
            height: iconRoot.bodyH
            radius: Math.max(1.8, Math.round(iconRoot.iconSize * 0.12))
            color: "transparent"
            border.width: iconRoot.strokeW
            border.color: iconRoot.iconColor
            antialiasing: true

            Row {
                anchors.centerIn: parent
                spacing: Math.max(1.5, Math.round(iconRoot.iconSize * 0.09))

                Repeater {
                    model: 3
                    Rectangle {
                        width: Math.max(2, Math.round(iconRoot.bodyW * 0.16))
                        height: Math.max(3, Math.round(iconRoot.bodyH * 0.46))
                        radius: 0.8
                        color: iconRoot.iconColor
                        antialiasing: true
                    }
                }
            }
        }

        // Bottom contact pins
        Row {
            anchors.top: stick.bottom
            anchors.topMargin: Math.max(1, Math.round(iconRoot.iconSize * 0.05))
            anchors.horizontalCenter: stick.horizontalCenter
            spacing: Math.max(1.5, Math.round(iconRoot.iconSize * 0.11))

            Repeater {
                model: 4
                Rectangle {
                    width: Math.max(1.4, iconRoot.strokeW)
                    height: Math.max(2.0, Math.round(iconRoot.iconSize * 0.14))
                    radius: width / 2
                    color: iconRoot.iconColor
                    antialiasing: true
                }
            }
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Apple Indigo RingProgress + Centered 16px RAM Icon)
    // =========================================================================
    Item {
        id: minimalView
        visible: memoryIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: memoryIsland.pct / 100.0
            accentColor: memoryIsland.accent
            strokeWidth: 2.4
        }

        RamVectorIcon {
            anchors.centerIn: parent
            iconColor: memoryIsland.accent
            iconSize: 16
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110, Large 70x70 RingProgress + Used/Avail)
    // =========================================================================
    RowLayout {
        id: extendedView
        visible: memoryIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 14
        anchors.bottomMargin: 14
        spacing: 18

        Item {
            Layout.preferredWidth: 72
            Layout.preferredHeight: 72
            Layout.alignment: Qt.AlignVCenter

            RingProgress {
                anchors.fill: parent
                value: memoryIsland.pct / 100.0
                accentColor: memoryIsland.accent
                trackColor: Qt.rgba(1, 1, 1, 0.10)
                strokeWidth: 6.0
            }

            Column {
                anchors.centerIn: parent
                spacing: 0

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: memoryIsland.pct + "%"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    textFormat: Text.PlainText
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "RAM"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Used"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: memoryIsland.usedText
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontMd
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    text: "Available"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: memoryIsland.availText
                    color: memoryIsland.accent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontMd
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    textFormat: Text.PlainText
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (320x288 — Summary + Scrollable Top 10 Procs)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: memoryIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 4
        anchors.bottomMargin: 8
        spacing: 8

        // Compact top summary bar
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 2
            Layout.rightMargin: 2
            spacing: 10

            Item {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                Layout.alignment: Qt.AlignVCenter

                RingProgress {
                    anchors.fill: parent
                    value: memoryIsland.pct / 100.0
                    accentColor: memoryIsland.accent
                    strokeWidth: 3.0
                }

                RamVectorIcon {
                    anchors.centerIn: parent
                    iconColor: memoryIsland.accent
                    iconSize: 15
                }
            }

            Text {
                text: memoryIsland.pct + "%"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: 20
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
            }

            Item { Layout.fillWidth: true }

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: memoryIsland.usedText + " / " + memoryIsland.totalText
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.Medium
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: memoryIsland.availText + " free"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.features: ({ "tnum": 1 })
                    textFormat: Text.PlainText
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        // Scrollable top 10 memory-hungry processes
        ListView {
            id: procList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: memoryIsland.processes

            delegate: Rectangle {
                id: procRow

                required property var modelData
                required property int index

                readonly property bool confirming: memoryIsland.confirmKillPid === modelData.pid
                readonly property bool isKilling: TelemetryService.killingPid === modelData.pid

                width: procList.width
                height: 30
                radius: 8
                antialiasing: true

                color: {
                    if (confirming) return Theme.accentSurface(Theme.critical, 0.16);
                    if (rowArea.containsMouse) return Qt.rgba(1, 1, 1, 0.08);
                    return "transparent";
                }

                Behavior on color {
                    ColorAnimation { duration: Theme.animFast }
                }

                // Standard process display row (right-click reveals inline kill confirmation)
                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    visible: !procRow.confirming
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.ArrowCursor

                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            memoryIsland.confirmKillPid = procRow.modelData.pid;
                        } else if (memoryIsland.confirmKillPid !== -1) {
                            memoryIsland.confirmKillPid = -1;
                        }
                    }
                }

                RowLayout {
                    visible: !procRow.confirming
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: procRow.modelData.name
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSm
                        font.weight: procRow.index === 0 ? Font.DemiBold : Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        text: String(procRow.modelData.pid)
                        color: Theme.textMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.preferredWidth: 56
                        horizontalAlignment: Text.AlignRight
                        text: procRow.modelData.memText
                        color: procRow.index === 0 ? memoryIsland.accent : Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSm
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        textFormat: Text.PlainText
                    }
                }

                // Inline Wayland-safe kill confirmation strip
                RowLayout {
                    visible: procRow.confirming
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 6
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: procRow.isKilling
                            ? ("Stopping " + procRow.modelData.name + "...")
                            : ("Kill " + procRow.modelData.name + "?")
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontXs
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Rectangle {
                        id: killBtn
                        Layout.preferredWidth: 44
                        Layout.preferredHeight: 22
                        radius: 6
                        color: killBtnArea.pressed
                            ? Qt.darker(Theme.critical, 1.15)
                            : (killBtnArea.containsMouse ? Qt.lighter(Theme.critical, 1.08) : Theme.critical)
                        opacity: procRow.isKilling ? 0.5 : 1.0
                        antialiasing: true

                        Text {
                            anchors.centerIn: parent
                            text: "Kill"
                            color: "#FFFFFF"
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontXs
                            font.weight: Font.DemiBold
                            textFormat: Text.PlainText
                        }

                        MouseArea {
                            id: killBtnArea
                            anchors.fill: parent
                            enabled: !procRow.isKilling
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                TelemetryService.killProcess(procRow.modelData.pid);
                                memoryIsland.confirmKillPid = -1;
                            }
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 24
                        Layout.preferredHeight: 22
                        radius: 6
                        color: cancelBtnArea.containsMouse ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                        antialiasing: true

                        IconGlyph {
                            anchors.centerIn: parent
                            glyph: "\uf00d"
                            color: Theme.textPrimary
                            size: 10
                        }

                        MouseArea {
                            id: cancelBtnArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: memoryIsland.confirmKillPid = -1
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: procList.count === 0
                text: "Sampling processes..."
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                textFormat: Text.PlainText
            }
        }
    }
}
