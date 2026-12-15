import QtQuick
import QtQuick.Layouts
import "../../core"
import "../../components"
import "../../services"

Item {
    id: diskIsland

    // Standard Reticle Island Contract (2-stage only: minimal & extended; NO expanded stage)
    property string stage: "minimal"
    property bool detached: false
    property var windowRef: null

    readonly property color accent: Theme.diskTeal
    readonly property int pct: TelemetryService.diskPercent
    readonly property string diskName: TelemetryService.diskName
    readonly property int usedGb: TelemetryService.diskUsedGb
    readonly property int availGb: TelemetryService.diskAvailableGb
    readonly property int totalGb: TelemetryService.diskTotalGb

    implicitWidth: stage === "minimal" ? Theme.islandMinimalSize : Theme.islandExtendedWidth
    implicitHeight: stage === "minimal" ? Theme.islandMinimalSize : Theme.islandExtendedHeight

    // SF-Symbol-inspired crisp SSD / drive enclosure icon
    component SsdVectorIcon: Item {
        id: iconRoot

        property color iconColor: Theme.diskTeal
        property real iconSize: 16

        implicitWidth: iconSize
        implicitHeight: iconSize

        readonly property real bodyW: Math.round(iconSize * 0.86)
        readonly property real bodyH: Math.round(iconSize * 0.54)
        readonly property real strokeW: Math.max(1.3, iconSize * 0.088)

        Rectangle {
            anchors.centerIn: parent
            width: iconRoot.bodyW
            height: iconRoot.bodyH
            radius: Math.max(2.2, Math.round(iconRoot.iconSize * 0.16))
            color: "transparent"
            border.width: iconRoot.strokeW
            border.color: iconRoot.iconColor
            antialiasing: true

            // Crisp drive slot bar on left
            Rectangle {
                anchors.left: parent.left
                anchors.leftMargin: Math.max(2.5, Math.round(parent.width * 0.18))
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(3.5, Math.round(parent.width * 0.34))
                height: Math.max(1.4, iconRoot.strokeW)
                radius: height / 2
                color: iconRoot.iconColor
                antialiasing: true
            }

            // Solid drive status LED dot on right
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: Math.max(2.5, Math.round(parent.width * 0.17))
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(2.2, Math.round(iconRoot.iconSize * 0.15))
                height: width
                radius: width / 2
                color: iconRoot.iconColor
                antialiasing: true
            }
        }
    }

    // =========================================================================
    // STAGE 1: MINIMAL (32x32 Teal RingProgress + Centered 16px SSD Icon)
    // =========================================================================
    Item {
        id: minimalView
        visible: diskIsland.stage === "minimal"
        anchors.centerIn: parent
        width: Theme.islandMinimalSize
        height: Theme.islandMinimalSize

        RingProgress {
            anchors.fill: parent
            value: diskIsland.pct / 100.0
            accentColor: diskIsland.accent
            strokeWidth: 2.4
        }

        SsdVectorIcon {
            anchors.centerIn: parent
            iconColor: diskIsland.accent
            iconSize: 16
        }
    }

    // =========================================================================
    // STAGE 2: EXTENDED (Hover / Detached — 260x110 Capacity & Counters)
    // =========================================================================
    ColumnLayout {
        id: extendedView
        visible: diskIsland.stage !== "minimal"
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 14
        anchors.bottomMargin: 14
        spacing: 11

        // Header: SSD icon + elided disk name + % full
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                Layout.alignment: Qt.AlignVCenter
                radius: 10
                color: Theme.accentSurface(diskIsland.accent, 0.15)
                antialiasing: true

                SsdVectorIcon {
                    anchors.centerIn: parent
                    iconColor: diskIsland.accent
                    iconSize: 19
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: diskIsland.diskName
                    color: Theme.textPrimary
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSm
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Text {
                    Layout.fillWidth: true
                    text: diskIsland.totalGb > 0
                        ? (diskIsland.totalGb + " GB Total · " + TelemetryService.diskMount)
                        : TelemetryService.diskMount
                    color: Theme.textMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontXs
                    font.features: ({ "tnum": 1 })
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
            }

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: diskIsland.pct + "%"
                color: diskIsland.pct >= 90 ? Theme.critical : diskIsland.accent
                font.family: Theme.fontFamily
                font.pixelSize: 17
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
            }
        }

        // Subtle horizontal capacity bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 7
            radius: 3.5
            color: Theme.tileOffBg
            clip: true
            antialiasing: true

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Math.max(diskIsland.pct > 0 ? 6 : 0, Math.round(parent.width * (diskIsland.pct / 100.0)))
                radius: 3.5
                color: diskIsland.pct >= 90 ? Theme.critical : diskIsland.accent
                antialiasing: true

                Behavior on width {
                    NumberAnimation {
                        duration: Theme.scaledDuration(220)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }

        // Crisp Used GB / Available GB counters
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: diskIsland.usedGb + " GB used"
                color: Theme.textPrimary
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }

            Item { Layout.fillWidth: true }

            Text {
                text: diskIsland.availGb + " GB free"
                color: Theme.textMuted
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontXs
                font.weight: Font.Medium
                font.features: ({ "tnum": 1 })
                textFormat: Text.PlainText
            }
        }
    }
}
