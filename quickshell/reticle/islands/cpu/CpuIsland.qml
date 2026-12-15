import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../../core"
import "../../components"
import "../../services"

Item {
    id: cpuIsland

    // Standard Reticle Island Contract
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.amber
    readonly property int usage: TelemetryService.cpuUsage
    readonly property int temp: TelemetryService.cpuTemp
    readonly property string tempText: TelemetryService.cpuTempText
    readonly property string modelName: TelemetryService.cpuModel
    readonly property color tempColor: {
        if (temp >= 85) return Theme.critical;
        if (temp >= 72) return accent;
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

    // SF-Symbol-inspired vector CPU die with rounded pins
    component CpuVectorIcon: Item {
        id: iconRoot

        property color iconColor: Theme.amber
        property real iconSize: 16

        implicitWidth: iconSize
        implicitHeight: iconSize

        Shape {
            id: cpuPinShape
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            antialiasing: true

            readonly property real u: Math.min(width, height) / 20.0

            // Pins (2 per side)
            ShapePath {
                fillColor: "transparent"
                strokeColor: iconRoot.iconColor
                strokeWidth: Math.max(1.35, iconRoot.iconSize * 0.095)
                capStyle: ShapePath.RoundCap

                // Top pins
                startX: 7.2 * cpuPinShape.u; startY: 2.0 * cpuPinShape.u
                PathLine { x: 7.2 * cpuPinShape.u; y: 4.4 * cpuPinShape.u }
                PathMove { x: 12.8 * cpuPinShape.u; y: 2.0 * cpuPinShape.u }
                PathLine { x: 12.8 * cpuPinShape.u; y: 4.4 * cpuPinShape.u }
                // Bottom pins
                PathMove { x: 7.2 * cpuPinShape.u; y: 15.6 * cpuPinShape.u }
                PathLine { x: 7.2 * cpuPinShape.u; y: 18.0 * cpuPinShape.u }
                PathMove { x: 12.8 * cpuPinShape.u; y: 15.6 * cpuPinShape.u }
                PathLine { x: 12.8 * cpuPinShape.u; y: 18.0 * cpuPinShape.u }
                // Left pins
                PathMove { x: 2.0 * cpuPinShape.u; y: 7.2 * cpuPinShape.u }
                PathLine { x: 4.4 * cpuPinShape.u; y: 7.2 * cpuPinShape.u }
                PathMove { x: 2.0 * cpuPinShape.u; y: 12.8 * cpuPinShape.u }
                PathLine { x: 4.4 * cpuPinShape.u; y: 12.8 * cpuPinShape.u }
                // Right pins
                PathMove { x: 15.6 * cpuPinShape.u; y: 7.2 * cpuPinShape.u }
                PathLine { x: 18.0 * cpuPinShape.u; y: 7.2 * cpuPinShape.u }
                PathMove { x: 15.6 * cpuPinShape.u; y: 12.8 * cpuPinShape.u }
                PathLine { x: 18.0 * cpuPinShape.u; y: 12.8 * cpuPinShape.u }
            }
        }

        // Outer package frame
        Rectangle {
            anchors.centerIn: parent
            width: Math.round(iconRoot.iconSize * 0.56)
            height: width
            radius: Math.max(2, Math.round(iconRoot.iconSize * 0.14))
            color: "transparent"
            border.width: Math.max(1.35, iconRoot.iconSize * 0.095)
            border.color: iconRoot.iconColor
            antialiasing: true

            // Solid inner silicon die
            Rectangle {
                anchors.centerIn: parent
                width: Math.max(3, Math.round(parent.width * 0.44))
                height: width
                radius: Math.max(1, Math.round(width * 0.25))
                color: iconRoot.iconColor
                antialiasing: true
            }
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Amber RingProgress + Centered 16px CPU Icon)
    // =========================================================================
    Item {
        id: minimalView
        visible: cpuIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: cpuIsland.usage / 100.0
            accentColor: cpuIsland.accent
            strokeWidth: 2.4
        }

        CpuVectorIcon {
            anchors.centerIn: parent
            iconColor: cpuIsland.accent
            iconSize: 16
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover — 260x110)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: cpuIsland.stage === "extended"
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
                color: Theme.accentSurface(cpuIsland.accent, 0.15)
                antialiasing: true

                CpuVectorIcon {
                    anchors.centerIn: parent
                    iconColor: cpuIsland.accent
                    iconSize: 21
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    text: cpuIsland.usage + "%"
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: 24
                    font.weight: Font.DemiBold
                    font.features: ({ "tnum": 1 })
                    renderType: Text.NativeRendering
                    textFormat: Text.PlainText
                }

                Text {
                    text: "CPU Load"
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
                    text: cpuIsland.tempText
                    color: cpuIsland.tempColor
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

        // Clean hairline load bar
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
                width: Math.round(parent.width * (cpuIsland.usage / 100.0))
                radius: 2.5
                color: cpuIsland.accent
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
        visible: cpuIsland.stage === "expanded"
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
                color: Theme.accentSurface(cpuIsland.accent, 0.15)
                antialiasing: true

                CpuVectorIcon {
                    anchors.centerIn: parent
                    iconColor: cpuIsland.accent
                    iconSize: 20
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
                        text: cpuIsland.usage + "%"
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
                        text: cpuIsland.tempText
                        color: cpuIsland.tempColor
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
                    text: cpuIsland.modelName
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
            samples: TelemetryService.cpuHistory
            accentColor: cpuIsland.accent
        }
    }
}
