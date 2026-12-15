import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: gpuIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.gpuGreen
    readonly property int usage: TelemetryService.gpuUsage
    readonly property int temp: TelemetryService.gpuTemp
    readonly property string tempText: TelemetryService.gpuTempText
    readonly property string modelName: TelemetryService.gpuModel
    readonly property color tempColor: {
        if (temp >= 85) return Theme.critical;
        if (temp >= 75) return Theme.amber;
        return Theme.textPrimary;
    }

    implicitWidth: {
        if (stage === "expanded") return Theme.islandExpandedWidth;
        if (stage === "extended") return Theme.islandExtendedWidth;
        return Theme.islandMinimalSize;
    }

    implicitHeight: {
        if (stage === "expanded") return 174;
        if (stage === "extended") return Theme.islandExtendedHeight;
        return Theme.islandMinimalSize;
    }

    // SF-Symbol-inspired crisp GPU card icon with dual fan hubs and PCIe bracket
    component GpuVectorIcon: Item {
        id: iconRoot

        property color iconColor: Theme.gpuGreen
        property real iconSize: 16

        implicitWidth: iconSize
        implicitHeight: iconSize

        readonly property real bodyW: Math.round(iconSize * 0.86)
        readonly property real bodyH: Math.round(iconSize * 0.56)
        readonly property real strokeW: Math.max(1.3, iconSize * 0.088)

        // Main GPU shroud
        Rectangle {
            id: shroud
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -Math.round(iconRoot.iconSize * 0.04)
            width: iconRoot.bodyW
            height: iconRoot.bodyH
            radius: Math.max(2, Math.round(iconRoot.iconSize * 0.14))
            color: "transparent"
            border.width: iconRoot.strokeW
            border.color: iconRoot.iconColor
            antialiasing: true

            Row {
                anchors.centerIn: parent
                spacing: Math.max(1.5, Math.round(iconRoot.iconSize * 0.11))

                Rectangle {
                    width: Math.max(3, Math.round(iconRoot.bodyH * 0.48))
                    height: width
                    radius: width / 2
                    color: iconRoot.iconColor
                    antialiasing: true
                }

                Rectangle {
                    width: Math.max(3, Math.round(iconRoot.bodyH * 0.48))
                    height: width
                    radius: width / 2
                    color: iconRoot.iconColor
                    antialiasing: true
                }
            }
        }

        // Bottom PCIe connector bar
        Rectangle {
            anchors.top: shroud.bottom
            anchors.topMargin: Math.max(1, Math.round(iconRoot.iconSize * 0.06))
            anchors.horizontalCenter: shroud.horizontalCenter
            anchors.horizontalCenterOffset: -Math.round(iconRoot.iconSize * 0.06)
            width: Math.round(shroud.width * 0.52)
            height: Math.max(1.4, iconRoot.strokeW)
            radius: height / 2
            color: iconRoot.iconColor
            antialiasing: true
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 NVIDIA Green RingProgress + Centered 16px GPU Icon)
    // =========================================================================
    Item {
        id: minimalView
        visible: gpuIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: gpuIsland.usage / 100.0
            accentColor: gpuIsland.accent
            strokeWidth: 2.4
        }

        GpuVectorIcon {
            anchors.centerIn: parent
            iconColor: gpuIsland.accent
            iconSize: 16
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: gpuIsland.stage === "extended"
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 16
        anchors.bottomMargin: 16
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 38
                Layout.preferredHeight: 38
                Layout.alignment: Qt.AlignVCenter
                radius: 11
                color: Theme.accentSurface(gpuIsland.accent, 0.15)
                antialiasing: true

                GpuVectorIcon {
                    anchors.centerIn: parent
                    iconColor: gpuIsland.accent
                    iconSize: 22
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    text: gpuIsland.usage + "%"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 24
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    textFormat: Text.PlainText
                }

                Text {
                    text: "GPU Load"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.preferredHeight: 34
                Layout.alignment: Qt.AlignVCenter
                color: Qt.rgba(1, 1, 1, 0.08)
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: gpuIsland.tempText
                    color: gpuIsland.tempColor
                    font.family: Theme.fontFamily
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.alignment: Qt.AlignRight
                    text: "Temp"
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.Medium
                    textFormat: Text.PlainText
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 5
            radius: 2.5
            color: Theme.tileOffBg
            clip: true
            antialiasing: true

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.round(parent.width * (gpuIsland.usage / 100.0))
                radius: 2.5
                color: gpuIsland.accent
                antialiasing: true

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.scaledDuration(220)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    // =========================================================================
    // STAGE 3: EXPANDED / DETACHED (320x174 + IslandChrome provided by Host)
    // =========================================================================
    ColumnLayout {
        id: expandedView
        visible: gpuIsland.stage === "expanded"
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 4
        anchors.bottomMargin: 8
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 36
                Layout.preferredHeight: 36
                Layout.alignment: Qt.AlignVCenter
                radius: 10
                color: Theme.accentSurface(gpuIsland.accent, 0.15)
                antialiasing: true

                GpuVectorIcon {
                    anchors.centerIn: parent
                    iconColor: gpuIsland.accent
                    iconSize: 21
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: gpuIsland.usage + "%"
                        color: Theme.textPrimary
                        font.family: Theme.fontFamily
                        font.pixelSize: 24
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        renderType: Text.NativeRendering
                        textFormat: Text.PlainText
                    }

                    Rectangle {
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: 16
                        Layout.alignment: Qt.AlignVCenter
                        color: Qt.rgba(1, 1, 1, 0.10)
                    }

                    Text {
                        text: gpuIsland.tempText
                        color: gpuIsland.tempColor
                        font.family: Theme.fontFamily
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                        renderType: Text.NativeRendering
                        textFormat: Text.PlainText
                    }

                    Item { Layout.fillWidth: true }
                }

                Text {
                    Layout.fillWidth: true
                    text: gpuIsland.modelName
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.weight: Font.Normal
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Qt.rgba(1, 1, 1, 0.08)
        }

        SparklineGraph {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: 84
            samples: TelemetryService.gpuHistory
            accentColor: gpuIsland.accent
        }
    }
}
